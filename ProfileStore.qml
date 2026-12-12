// SPDX-License-Identifier: GPL-3.0-or-later
//
// Four local profiles and JSON backups, kept on the PC like the reference app:
// the keyboard stores one configuration, the slots hold snapshots of it.

pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "i18n"

Singleton {
    id: root

    readonly property int slotCount: 4
    readonly property string configDir: `${Quickshell.env("XDG_CONFIG_HOME") || `${Quickshell.env("HOME")}/.config`}/caelestia-io-type84`
    readonly property string path: `${root.configDir}/profiles.json`
    readonly property string backupDir: `${root.configDir}/backups`

    property int active: 0
    property var names: ["", "", "", ""]
    property var slots: [null, null, null, null]
    property var backups: []
    property bool busy: false
    property string error: ""
    property bool loaded: false

    function load(text) {
        try {
            const data = JSON.parse(text);
            if (typeof data.active === "number")
                root.active = Math.max(0, Math.min(root.slotCount - 1, data.active));
            if (Array.isArray(data.names))
                root.names = data.names.slice(0, root.slotCount);
            if (Array.isArray(data.profiles))
                root.slots = data.profiles.slice(0, root.slotCount);
        } catch (e) {
            console.warn("profiles.json:", e);
        }
        while (root.names.length < root.slotCount)
            root.names.push("");
        while (root.slots.length < root.slotCount)
            root.slots.push(null);
        root.loaded = true;
    }

    function save() {
        if (!root.loaded)
            return;
        file.setText(JSON.stringify({
            active: root.active,
            names: root.names,
            profiles: root.slots
        }, null, 2) + "\n");
    }

    onActiveChanged: root.save()

    function name(index) {
        return root.names[index] || I18n.t("settings.profile.default", index + 1);
    }

    function setName(index, value) {
        const next = root.names.slice();
        next[index] = value;
        root.names = next;
        root.save();
    }

    // One call per daemon request; resolves null on error so capture can fail fast.
    function call(method, params) {
        return new Promise(resolve => {
            DaemonClient.request(method, params, result => resolve(result || null));
        });
    }

    function capture() {
        const status = DaemonClient.status;
        return Promise.resolve()
            .then(() => root.call("led.get"))
            .then(led => root.call("led.custom.get").then(custom => {
                if (!led)
                    return null;
                return root.call("keys.get", { fn: false }).then(base => root.call("keys.get", { fn: true }).then(fn => root.call("rt.get").then(rt => root.call("dks.get").then(dks => root.call("macro.get").then(macros => {
                    if (!base || !fn || !rt || !dks || !macros)
                        return null;
                    return {
                        schema: "caelestia-io-type84-snapshot-v1",
                        savedAt: new Date().toISOString().slice(0, 19),
                        fwVersion: status.device ? status.device.firmware : "",
                        rtPrecision: rt.rtPrecision,
                        game: status.game,
                        led: led,
                        customLed: custom ? custom.colors : null,
                        keysBase: base.bindings,
                        keysFn: fn.bindings,
                        rt: rt.entries,
                        dks: dks.entries,
                        macros: macros.macros.map(m => ({ id: m.id, steps: m.steps || [] }))
                    };
                })))));
            }));
    }

    function apply(snapshot) {
        if (!snapshot || snapshot.schema !== "caelestia-io-type84-snapshot-v1")
            return Promise.resolve(false);
        const steps = [];
        if (snapshot.game)
            steps.push(["game.set", snapshot.game]);
        if (snapshot.led)
            steps.push(["led.set", snapshot.led]);
        if (snapshot.customLed)
            steps.push(["led.custom.set", { colors: snapshot.customLed }]);
        if (snapshot.keysBase)
            steps.push(["keys.set", { fn: false, bindings: snapshot.keysBase }]);
        if (snapshot.keysFn)
            steps.push(["keys.set", { fn: true, bindings: snapshot.keysFn }]);
        if (snapshot.rt)
            steps.push(["rt.set", { entries: snapshot.rt }]);
        if (snapshot.dks)
            steps.push(["dks.set", { entries: snapshot.dks }]);
        if (snapshot.macros)
            steps.push(["macro.set", { macros: snapshot.macros }]);

        return steps.reduce((chain, step) => chain.then(ok => ok && root.call(step[0], step[1]).then(result => result !== null)), Promise.resolve(true));
    }

    function saveSlot(index) {
        if (root.busy)
            return;
        root.busy = true;
        root.error = "";
        root.capture().then(snapshot => {
            if (!snapshot) {
                root.error = DaemonClient.lastError || "capture failed";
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
        });
    }

    function loadSlot(index) {
        const snapshot = root.slots[index];
        if (!snapshot || root.busy)
            return;
        root.busy = true;
        root.error = "";
        root.apply(snapshot).then(ok => {
            if (!ok) {
                root.error = DaemonClient.lastError || "apply failed";
                return;
            }
            root.active = index;
            root.save();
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

    property string selectedBackup: ""

    function exportBackup() {
        if (root.busy)
            return;
        root.busy = true;
        root.error = "";
        root.capture().then(snapshot => {
            if (!snapshot) {
                root.error = DaemonClient.lastError || "capture failed";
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
        reader.path = `${root.backupDir}/${root.selectedBackup}`;
        reader.reload();
    }

    function applyImported(text) {
        let snapshot;
        try {
            snapshot = JSON.parse(text);
        } catch (e) {
            root.error = I18n.t("settings.backup.badJson");
            return;
        }
        root.busy = true;
        root.apply(snapshot).then(ok => {
            if (!ok) {
                root.error = I18n.t("settings.backup.badSchema");
                root.busy = false;
                return;
            }
            DaemonClient.refresh();
            root.busy = false;
            root.applied(-1);
        });
    }

    FileView {
        id: file

        path: root.path
        atomicWrites: true
        onLoaded: root.load(text())
        onLoadFailed: root.loaded = true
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
            root.refreshBackups();
            root.applied(-2);
        }
        onSaveFailed: {
            root.error = I18n.t("settings.backup.writeFailed");
            root.busy = false;
        }
    }
}
