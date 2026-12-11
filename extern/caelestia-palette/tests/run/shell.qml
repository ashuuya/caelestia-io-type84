// SPDX-License-Identifier: GPL-3.0-or-later
//
// Unit test harness for Caelestia Palette. Runs inside Quickshell because the
// Quickshell QML plugin is statically linked into the qs binary and cannot be
// loaded by qmltestrunner. See tests/run.sh for the runner.

import QtQuick
import Quickshell
import Quickshell.Io
import "palette"

ShellRoot {
    id: root

    readonly property string fixturePath: Quickshell.env("CAELESTIA_PALETTE_SCHEME") || ""
    readonly property string expectedMode: Quickshell.env("CAELESTIA_PALETTE_MODE") || ""
    readonly property string failureCase: Quickshell.env("CAELESTIA_PALETTE_FAILURE") || ""
    readonly property string wallpaperPath: Quickshell.env("CAELESTIA_PALETTE_WALLPAPER") || ""
    readonly property string whiteWallpaper: `${Quickshell.shellRoot}/../fixtures/wallpaper-white.png`

    property int passes: 0
    property int failures: 0
    property int changedCount: 0
    property bool finished: false
    property bool fixtureChecked: false
    property bool reloadStarted: false
    property bool reloadChecked: false
    property bool wallpaperStarted: false
    property real deadline: 0
    property int changedBeforeWallpaper: 0
    property string nextMode: ""
    property string nextPrimary: ""

    function check(ok: bool, label: string): void {
        if (ok) {
            root.passes++;
            console.log(`PASS ${label}`);
        } else {
            root.failures++;
            console.log(`FAIL ${label}`);
        }
    }

    function checkEqual(actual: var, expected: var, label: string): void {
        root.check(actual === expected, `${label}: got ${actual}, expected ${expected}`);
    }

    function compareColour(actual: color, expected: var, label: string): void {
        const ok = Math.abs(actual.r - expected[0]) <= 0.004 && Math.abs(actual.g - expected[1]) <= 0.004 && Math.abs(actual.b - expected[2]) <= 0.004 && Math.abs(actual.a - expected[3]) <= 0.004;
        root.check(ok, `${label}: got [${actual.r}, ${actual.g}, ${actual.b}, ${actual.a}], expected [${expected.join(", ")}]`);
    }

    function finish(): void {
        if (root.finished)
            return;
        root.finished = true;
        poll.running = false;
        console.log(root.failures === 0 ? `TESTS PASSED ${root.passes}` : `TESTS FAILED ${root.failures} of ${root.passes + root.failures}`);
        Quickshell.execDetached(["kill", "-TERM", String(Quickshell.processId)]);
    }

    function runFixtureChecks(): void {
        const fixture = JSON.parse(fixtureFile.text());
        const keys = Object.keys(fixture.colours);

        root.checkEqual(CaelestiaPalette.mode, root.expectedMode, "mode");
        root.checkEqual(keys.length, 120, "fixture role count");
        root.checkEqual(Object.keys(CaelestiaPalette.colours).length, 120, "exposed role count");

        for (const key of keys) {
            const value = CaelestiaPalette.colours[key];
            root.check(typeof value === "string" && /^#[0-9a-f]{6}$/.test(value), `role ${key} is a lowercase colour`);
        }

        root.checkEqual(CaelestiaPalette.colours.primary, `#${fixture.colours.primary}`, "primary value");
        root.checkEqual(CaelestiaPalette.colours.success, `#${fixture.colours.success.toLowerCase()}`, "uppercase role is normalised");
        root.check(CaelestiaPalette.error === "", `no error (${CaelestiaPalette.error})`);
    }

    function runMathChecks(): void {
        const component = Qt.createComponent(Qt.resolvedUrl("palette/PaletteMath.qml"));
        root.check(component.status === Component.Ready, `PaletteMath loads (${component.errorString()})`);
        if (component.status !== Component.Ready)
            return;

        const raw = expectedFile.text();
        const cases = JSON.parse(raw).cases;
        for (const test of cases) {
            const math = component.createObject(root, test.context);
            if (math === null) {
                root.check(false, `${test.name}: cannot create PaletteMath`);
                continue;
            }
            const args = [test.input[0]].concat(test.args);
            root.compareColour(math[test.fn].apply(math, args), test.expected, test.name);
            math.destroy();
        }
    }

    function startReload(): void {
        const fixture = JSON.parse(fixtureFile.text());
        const next = JSON.parse(JSON.stringify(fixture));
        next.mode = next.mode === "dark" ? "light" : "dark";
        next.colours.primary = next.mode === "dark" ? "010203" : "fdfcfb";
        root.nextMode = next.mode;
        root.nextPrimary = `#${next.colours.primary}`;
        root.reloadStarted = true;
        writer.setText(JSON.stringify(next));
    }

    function tick(): void {
        if (root.finished)
            return;

        if (Date.now() > root.deadline) {
            root.check(false, "timed out");
            root.finish();
            return;
        }

        if (root.failureCase !== "") {
            if (CaelestiaPalette.error === "")
                return;
            root.check(!CaelestiaPalette.ready, `${root.failureCase}: not ready`);
            root.check(CaelestiaPalette.error.length > 0, `${root.failureCase}: error is set (${CaelestiaPalette.error})`);
            if (root.failureCase === "invalid JSON")
                root.check(CaelestiaPalette.error.includes("invalid JSON"), `${root.failureCase}: parse error reported (${CaelestiaPalette.error})`);
            if (root.failureCase === "bad colour")
                root.check(CaelestiaPalette.error.includes("invalid colour"), `${root.failureCase}: colour error reported (${CaelestiaPalette.error})`);
            root.checkEqual(CaelestiaPalette.mode, "", `${root.failureCase}: mode is empty`);
            root.checkEqual(Object.keys(CaelestiaPalette.colours).length, 0, `${root.failureCase}: no colours`);
            root.finish();
            return;
        }

        if (!root.fixtureChecked) {
            if (CaelestiaPalette.error !== "") {
                root.check(false, `palette error: ${CaelestiaPalette.error}`);
                root.finish();
                return;
            }
            if (!CaelestiaPalette.ready)
                return;
            root.fixtureChecked = true;
            root.runFixtureChecks();
            root.runMathChecks();
            root.startReload();
            return;
        }

        if (root.reloadStarted && CaelestiaPalette.mode === root.nextMode && CaelestiaPalette.colours.primary === root.nextPrimary) {
            if (!root.reloadChecked) {
                root.reloadChecked = true;
                root.check(root.changedCount > 0, `changed signal emitted (${root.changedCount})`);
                root.checkEqual(CaelestiaPalette.colours.primary, root.nextPrimary, "live reload primary");
            }

            if (root.wallpaperPath === "") {
                root.finish();
                return;
            }

            if (!root.wallpaperStarted) {
                if (CaelestiaPalette.wallLuminance > 0.01)
                    return;
                root.check(CaelestiaPalette.wallLuminance < 0.01, `initial wall luminance is dark (${CaelestiaPalette.wallLuminance})`);
                root.changedBeforeWallpaper = root.changedCount;
                root.wallpaperStarted = true;
                wallpaperWriter.setText(root.whiteWallpaper);
                return;
            }

            if (CaelestiaPalette.wallLuminance > 0.9) {
                root.check(true, `wall luminance updated (${CaelestiaPalette.wallLuminance})`);
                root.checkEqual(root.changedCount, root.changedBeforeWallpaper, "wallpaper swap does not emit changed");
                root.finish();
            }
        }
    }

    Timer {
        id: poll

        interval: 50
        repeat: true
        running: true
        onTriggered: root.tick()
    }

    FileView {
        id: fixtureFile

        path: root.fixturePath
        blockLoading: true
        printErrors: false
    }

    FileView {
        id: expectedFile

        path: `${Quickshell.shellRoot}/../fixtures/expected.json`
        blockLoading: true
    }

    FileView {
        id: writer

        path: root.fixturePath
        watchChanges: false
    }

    FileView {
        id: wallpaperWriter

        path: root.wallpaperPath
        watchChanges: false
    }

    Connections {
        target: CaelestiaPalette

        function onChanged(): void {
            root.changedCount++;
        }
    }

    Component.onCompleted: root.deadline = Date.now() + 15000
}
