// SPDX-License-Identifier: GPL-3.0-or-later
//
// Contract test for the installed Caelestia.Palette module. It imports the
// module by URI, so it only passes when the package really landed in the QML
// import path. Run through tests/install.sh.

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.Palette

ShellRoot {
    id: root

    readonly property string fixturePath: Quickshell.env("CAELESTIA_PALETTE_SCHEME") || ""

    property int passes: 0
    property int failures: 0
    property bool finished: false
    property real deadline: 0

    function check(ok: bool, label: string): void {
        if (ok) {
            root.passes++;
            console.log(`PASS ${label}`);
        } else {
            root.failures++;
            console.log(`FAIL ${label}`);
        }
    }

    function finish(): void {
        if (root.finished)
            return;
        root.finished = true;
        poll.running = false;
        console.log(root.failures === 0 ? `TESTS PASSED ${root.passes}` : `TESTS FAILED ${root.failures} of ${root.passes + root.failures}`);
        Quickshell.execDetached(["kill", "-TERM", String(Quickshell.processId)]);
    }

    // Every member listed in CONTRACT.md must exist and keep its shape.
    function runChecks(): void {
        const api = CaelestiaPalette;

        root.check(api.ready === true, `ready (error: ${api.error})`);
        root.check(api.error === "" && typeof api.error === "string", "error is an empty string");
        root.check(api.mode === "dark" || api.mode === "light", `mode is dark or light (${api.mode})`);
        root.check(api.colours !== null && typeof api.colours === "object", "colours is an object");
        root.check(Object.keys(api.colours).length === 120, `colours has 120 roles (${Object.keys(api.colours).length})`);
        root.check(typeof api.wallLuminance === "number", "wallLuminance is a real");

        root.check(typeof api.changed === "function", "changed signal exists");
        root.check(typeof api.layer === "function", "layer() exists");
        root.check(typeof api.alterColour === "function", "alterColour() exists");
        root.check(typeof api.on === "function", "on() exists");

        const surface = api.colours.surface;
        root.check(typeof surface === "string" && /^#[0-9a-f]{6}$/.test(surface), `surface is a lowercase colour (${surface})`);

        // layer(colour, 0) is an alpha blend of the same colour.
        const base = Qt.rgba(0.5, 0.5, 0.5, 1);
        const zero = api.layer(base, 0);
        root.check(Math.abs(zero.r - 0.5) < 0.004 && Math.abs(zero.g - 0.5) < 0.004 && Math.abs(zero.b - 0.5) < 0.004, `layer(c, 0) keeps the colour (${zero})`);
        root.check(zero.a > 0 && zero.a <= 1, `layer(c, 0) sets an alpha (${zero.a})`);

        // Both documented alterColour forms take the alpha as the second argument.
        root.check(Math.abs(api.alterColour(base, 0.5).a - 0.5) < 0.004, "alterColour(c, alpha) alpha");
        root.check(Math.abs(api.alterColour(base, 0.5, 2).a - 0.5) < 0.004, "alterColour(c, alpha, layer) alpha");

        // on() picks light text on dark colours and dark text on light ones.
        root.check(Math.abs(api.on("#000000").hslLightness - 0.9) < 0.004, "on(dark) lightness 0.9");
        root.check(Math.abs(api.on("#ffffff").hslLightness - 0.1) < 0.004, "on(light) lightness 0.1");
        root.check(api.on("#000000").a === 1, "on() is opaque");
    }

    function tick(): void {
        if (root.finished)
            return;

        if (Date.now() > root.deadline) {
            root.check(false, "timed out waiting for the palette");
            root.finish();
            return;
        }

        if (CaelestiaPalette.error !== "") {
            root.check(false, `palette error: ${CaelestiaPalette.error}`);
            root.finish();
            return;
        }

        if (!CaelestiaPalette.ready)
            return;

        root.runChecks();
        root.finish();
    }

    Timer {
        id: poll

        interval: 50
        repeat: true
        running: true
        onTriggered: root.tick()
    }

    Component.onCompleted: {
        root.deadline = Date.now() + 10000;
        if (root.fixturePath === "")
            root.check(false, "CAELESTIA_PALETTE_SCHEME is not set");
    }
}
