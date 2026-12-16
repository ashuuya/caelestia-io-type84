// SPDX-License-Identifier: GPL-3.0-or-later
//
// Four local profiles and JSON backups, kept on the PC like the reference app:
// the keyboard stores one configuration, the slots hold snapshots of it. Old
// Python profile and backup files are converted on read, never rewritten.

pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "i18n"
import "js/profile.js" as ProfileFormat

Singleton {
    id: root

    readonly property int slotCount: 4
    readonly property string configDir: `${Quickshell.env("XDG_CONFIG_HOME") || `${Quickshell.env("HOME")}/.config`}/caelestia-io-type84`
    readonly property string legacyDir: `${Quickshell.env("XDG_CONFIG_HOME") || `${Quickshell.env("HOME")}/.config`}/io-type84`
    readonly property string path: `${root.configDir}/profiles.json`
    readonly property string backupDir: `${root.configDir}/backups`
    readonly property bool live: DaemonClient.status.connected === true && DaemonClient.status.sleeping !== true

    property int active: 0
    property var names: ["", "", "", ""]
    property var macroNames: ({})
    property var slots: [null, null, null, null]
    property var backups: []
    property bool busy: false
    property string error: ""
    property string notice: ""
    property bool loaded: false
    property string selectedBackup: ""
    property bool _legacyTried: false
    property bool _factoryChecked: false
    property bool _factoryBusy: false
    property bool _factoryNeedsCapture: false

    function parseStore(text, legacy) {
        const data = JSON.parse(text);
        if (!data || typeof data !== "object")
            throw new Error("profile file is not an object");
        const parsed = ProfileFormat.convertProfileStore(data);
        const oldSchema = data.active_profile !== undefined
            || (Array.isArray(data.profiles) && data.profiles.some(item => item && item.schema === ProfileFormat.schemaOld));
        root.active = parsed.active;
        root.names = parsed.names;
        root.macroNames = parsed.macroNames;
        root.slots = parsed.slots;
        root.loaded = true;
        if (legacy || oldSchema)
            root.save();
    }

    function load(text) {
        try {
            root.parseStore(text, false);
        } catch (e) {
            console.warn("profiles.json:", e);
            root.error = `${I18n.t("settings.backup.badJson")}: ${e.message}`;
            root.loaded = true;
        }
        root.normalizeSlots();
        root.tryFactoryCapture();
    }

    function loadLegacyProfiles(text) {
        try {
            root.parseStore(text, true);
        } catch (e) {
            console.warn("legacy profiles.json:", e);
            root.error = I18n.t("settings.profiles.migrateFailed", e.message);
            root.loaded = true;
        }
        root.normalizeSlots();
        root.tryFactoryCapture();
    }

    function normalizeSlots() {
        const nextNames = root.names.slice();
        while (nextNames.length < root.slotCount)
            nextNames.push("");
        root.names = nextNames;
        const nextSlots = root.slots.slice();
        while (nextSlots.length < root.slotCount)
            nextSlots.push(null);
        root.slots = nextSlots;
    }

    function save() {
        if (!root.loaded)
            return;
        file.setText(JSON.stringify({
            schema: "caelestia-io-type84-profiles-v1",
            active: root.active,
            names: root.names,
            macroNames: root.macroNames,
            profiles: root.slots
        }, null, 2) + "\n");
    }

    onActiveChanged: root.save()

    function name(index) {
        const stored = root.names[index] || "";
        const ru = `Профиль ${index + 1}`;
        const en = `Profile ${index + 1}`;
        if (stored === "" || stored === ru || stored === en)
            return I18n.t("settings.profile.default", index + 1);
        return stored;
    }

    function setName(index, value) {
        const next = root.names.slice();
        next[index] = value;
        root.names = next;
        root.save();
    }

    function rememberMacroNames(snapshot) {
        if (!snapshot || !Array.isArray(snapshot.macros))
            return;
        const next = Object.assign({}, root.macroNames);
        let changed = false;
        for (const macro of snapshot.macros) {
            if (!macro || !macro.name)
                continue;
            const key = String(macro.id);
            if (next[key] !== macro.name) {
                next[key] = macro.name;
                changed = true;
            }
        }
        if (changed) {
            root.macroNames = next;
            root.save();
        }
    }

    // One call per daemon request; resolves null on error so capture can fail fast.
    function call(method, params) {
        return new Promise(resolve => {
            DaemonClient.request(method, params, result => resolve(result || null));
        });
    }

    function capture() {
        return root.call("device.refresh").then(status => {
            if (!status || !status.game)
                return null;
            return root.call("led.get").then(led => {
                if (!led)
                    return null;
                return root.call("led.custom.get").then(custom => {
                    if (!custom)
                        return null;
                    return root.call("keys.get", { fn: false }).then(base => {
                        if (!base)
                            return null;
                        return root.call("keys.get", { fn: true }).then(fn => {
                            if (!fn)
                                return null;
                            return root.call("rt.get").then(rt => {
                                if (!rt)
                                    return null;
                                return root.call("dks.get").then(dks => {
                                    if (!dks)
                                        return null;
                                    return root.call("macro.get").then(macros => {
                                        if (!macros)
                                            return null;
                                        return {
                                            schema: ProfileFormat.schemaNew,
                                            savedAt: new Date().toISOString().slice(0, 19),
                                            fwVersion: status.device ? status.device.firmware : "",
                                            rtPrecision: rt.rtPrecision,
                                            game: status.game,
                                            led: led,
                                            customLed: custom.colors,
                                            keysBase: base.bindings,
                                            keysFn: fn.bindings,
                                            rt: rt.entries,
                                            dks: dks.entries,
                                            macros: (macros.macros || []).map(m => ({
                                                id: m.id,
                                                name: root.macroNames[String(m.id)] || m.name || "",
                                                steps: m.steps || []
                                            }))
                                        };
                                    });
                                });
                            });
                        });
                    });
                });
            });
        });
    }

    function apply(snapshot) {
        let normalized;
        try {
            normalized = ProfileFormat.normalizeSnapshot(snapshot, root.macroNames);
        } catch (e) {
            root.error = `${I18n.t("settings.backup.badSchema")}: ${e.message}`;
            return Promise.resolve(false);
        }
        const steps = [];
        if (normalized.game)
            steps.push(["game.set", normalized.game]);
        if (normalized.led)
            steps.push(["led.set", normalized.led]);
        if (normalized.customLed)
            steps.push(["led.custom.set", { colors: normalized.customLed }]);
        if (normalized.keysBase)
            steps.push(["keys.set", { fn: false, bindings: normalized.keysBase }]);
        if (normalized.keysFn)
            steps.push(["keys.set", { fn: true, bindings: normalized.keysFn }]);
        if (normalized.rt)
            steps.push(["rt.set", { entries: normalized.rt }]);
        if (normalized.dks)
            steps.push(["dks.set", { entries: normalized.dks }]);
        if (normalized.macros)
            steps.push(["macro.set", {
                macros: normalized.macros.map(macro => ({ id: macro.id, steps: macro.steps || [] }))
            }]);

        return steps.reduce((chain, step) => chain.then(ok => ok && root.call(step[0], step[1]).then(result => result !== null)), Promise.resolve(true));
    }

    function saveSlot(index) {
        if (root.busy)
            return;
        root.busy = true;
        root.error = "";
        root.notice = "";
        root.capture().then(snapshot => {
            if (!snapshot) {
                root.error = DaemonClient.lastError || I18n.t("settings.profile.captureFailed");
                return false;
            }
            const next = root.slots.slice();
            next[index] = snapshot;
            root.slots = next;
            root.active = index;
            root.save();
            return true;
        }).then(ok => {
            if (ok)
                root.done();
            else
                root.busy = false;
        });
    }

    function loadSlot(index) {
        const snapshot = root.slots[index];
        if (!snapshot || root.busy)
            return;
        root.busy = true;
        root.error = "";
        root.notice = "";
        root.apply(snapshot).then(ok => {
            if (!ok) {
                root.error = root.error || DaemonClient.lastError || I18n.t("settings.profile.applyFailed");
                root.busy = false;
                return;
            }
            root.rememberMacroNames(snapshot);
            root.active = index;
            root.save();
            root.notice = I18n.t("settings.profile.applied", root.name(index));
            DaemonClient.refresh();
            root.done();
        });
    }

    function done() {
        root.busy = false;
        root.applied(root.active);
    }

    signal applied(int index)

    function refreshBackups() {
        lister.running = true;
    }

    function exportBackup() {
        if (root.busy)
            return;
        root.busy = true;
        root.error = "";
        root.notice = "";
        root.capture().then(snapshot => {
            if (!snapshot) {
                root.error = DaemonClient.lastError || I18n.t("settings.profile.captureFailed");
                root.busy = false;
                return;
            }
            const stamp = snapshot.savedAt.replace(/[:T]/g, "-");
            writer.path = `${root.backupDir}/io-type84-backup-${stamp}.json`;
            writer.setText(JSON.stringify(snapshot, null, 2) + "\n");
        });
    }

    function importBackup() {
        if (root.busy || !root.selectedBackup)
            return;
        root.error = "";
        root.notice = "";
        reader.path = `${root.backupDir}/${root.selectedBackup}`;
        reader.reload();
    }

    function applyImported(text) {
        let parsed;
        try {
            parsed = JSON.parse(text);
        } catch (e) {
            root.error = I18n.t("settings.backup.badJson");
            return;
        }
        let snapshot;
        try {
            snapshot = ProfileFormat.normalizeSnapshot(parsed, root.macroNames);
        } catch (e) {
            root.error = `${I18n.t("settings.backup.badSchema")}: ${e.message}`;
            return;
        }
        root.busy = true;
        root.apply(snapshot).then(ok => {
            if (!ok) {
                root.error = root.error || DaemonClient.lastError || I18n.t("settings.profile.applyFailed");
                root.busy = false;
                return;
            }
            root.rememberMacroNames(snapshot);
            root.notice = I18n.t("settings.backup.applied");
            DaemonClient.refresh();
            root.busy = false;
            root.applied(-1);
        });
    }

    function checkFactory() {
        if (root._factoryChecked || root._factoryBusy)
            return;
        if (root.backups.indexOf("factory-initial-backup.json") >= 0) {
            root._factoryChecked = true;
            return;
        }
        root._factoryBusy = true;
        legacyFactory.path = `${root.legacyDir}/factory-initial-backup.json`;
        legacyFactory.reload();
    }

    function tryFactoryCapture() {
        if (!root._factoryNeedsCapture || root._factoryBusy || root._factoryChecked || !root.loaded || !root.live)
            return;
        root._factoryBusy = true;
        root.capture().then(snapshot => {
            if (!snapshot) {
                root._factoryBusy = false;
                return;
            }
            factoryWriter.path = `${root.backupDir}/factory-initial-backup.json`;
            factoryWriter.setText(JSON.stringify(snapshot, null, 2) + "\n");
        });
    }

    onLiveChanged: {
        if (root.live)
            root.tryFactoryCapture();
    }

    FileView {
        id: file

        path: root.path
        atomicWrites: true
        onLoaded: root.load(text())
        onLoadFailed: {
            if (!root._legacyTried) {
                root._legacyTried = true;
                legacyProfiles.path = `${root.legacyDir}/profiles.json`;
                legacyProfiles.reload();
            } else {
                root.loaded = true;
                root.normalizeSlots();
                root.tryFactoryCapture();
            }
        }
    }

    FileView {
        id: legacyProfiles

        path: ""
        onLoaded: root.loadLegacyProfiles(text())
        onLoadFailed: {
            root.loaded = true;
            root.normalizeSlots();
            root.tryFactoryCapture();
        }
    }

    FileView {
        id: legacyFactory

        path: ""
        onLoaded: {
            try {
                const snapshot = ProfileFormat.normalizeSnapshot(JSON.parse(text()), root.macroNames);
                factoryWriter.path = `${root.backupDir}/factory-initial-backup.json`;
                factoryWriter.setText(JSON.stringify(snapshot, null, 2) + "\n");
            } catch (e) {
                console.warn("legacy factory backup:", e);
                root._factoryBusy = false;
                root._factoryNeedsCapture = true;
                root.tryFactoryCapture();
            }
        }
        onLoadFailed: {
            root._factoryBusy = false;
            root._factoryNeedsCapture = true;
            root.tryFactoryCapture();
        }
    }

    FileView {
        id: factoryWriter

        path: ""
        atomicWrites: true
        onSaved: {
            root._factoryBusy = false;
            root._factoryNeedsCapture = false;
            root._factoryChecked = true;
            root.refreshBackups();
        }
        onSaveFailed: {
            root._factoryBusy = false;
            root._factoryChecked = true;
            console.warn("factory-initial-backup.json: write failed");
        }
    }

    Process {
        command: ["mkdir", "-p", root.configDir, root.backupDir]
        running: true
        onExited: root.refreshBackups()
    }

    Process {
        id: lister

        command: ["ls", "-1", root.backupDir]
        stdout: StdioCollector {
            onStreamFinished: {
                const list = text.split("\n").map(line => line.trim()).filter(line => line.endsWith(".json"));
                root.backups = list;
                if (list.length > 0 && list.indexOf(root.selectedBackup) < 0)
                    root.selectedBackup = list[list.length - 1];
                root.checkFactory();
            }
        }
    }

    FileView {
        id: reader

        path: ""
        onLoaded: {
            if (root.selectedBackup)
                root.applyImported(text());
        }
        onLoadFailed: {
            if (root.selectedBackup)
                root.error = I18n.t("settings.backup.readFailed");
        }
    }

    FileView {
        id: writer

        path: ""
        atomicWrites: true
        onSaved: {
            root.busy = false;
            root.notice = I18n.t("settings.backup.saved");
            root.refreshBackups();
            root.applied(-2);
        }
        onSaveFailed: {
            root.error = I18n.t("settings.backup.writeFailed");
            root.busy = false;
        }
    }
}
