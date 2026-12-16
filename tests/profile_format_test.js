// SPDX-License-Identifier: GPL-3.0-or-later
//
// Host-side checks for the Python profile/backup converter. Runs under node:
// the QML library's .pragma line is stripped before evaluation.

const fs = require("fs");
const path = require("path");
const vm = require("vm");
const assert = require("assert");

const source = fs.readFileSync(path.join(__dirname, "..", "js", "profile.js"), "utf8")
    .replace(/^\.pragma library\s*$/m, "");
const ctx = {};
vm.createContext(ctx);
vm.runInContext(source, ctx);

function hexOf(bytes) {
    return Buffer.from(bytes).toString("hex");
}

const custom = new Uint8Array(512);
const colorIndex = 3;
custom[colorIndex * 4] = colorIndex;
custom[colorIndex * 4 + 1] = 10;
custom[colorIndex * 4 + 2] = 20;
custom[colorIndex * 4 + 3] = 30;

const keys = new Uint8Array(512);
keys[4] = 2; keys[5] = 0; keys[6] = 41; keys[7] = 0;

const rt = new Uint8Array(1024);
rt[0] = 1; rt[1] = 3;
rt[2] = 0x10; rt[3] = 0x27; // trigger raw 10000 -> 10 mm at precision 2
rt[4] = 0xe8; rt[5] = 0x03; // press raw 1000 -> 1 mm at precision 2
rt[6] = 0xf4; rt[7] = 0x01; // release raw 500 -> 0.5 mm

const dks = new Uint8Array(1024);
dks[0] = 8; dks[1] = 26; dks[2] = 26; dks[3] = 8;
dks[5] = 4; dks[7] = 5; dks[9] = 6; dks[11] = 7;
dks[12] = 0x01 | 0x20; // stage 0: action0 tap, action1 hold

const raw = new Uint8Array(56);
raw[1] = 1; raw[2] = 1; raw[3] = 5; raw[4] = 7; raw[5] = 4; raw[6] = 1; raw[7] = 9;
raw[8] = 12; raw[9] = 34; raw[11] = 2; raw[14] = 1; raw[15] = 1; raw[16] = 3;

const oldStore = {
    active_profile: 1,
    profile_names: ["Apex", "Profile 2", "Профиль 3", "Профиль 4"],
    macro_names: { "2": "Combo" },
    profiles: [
        {
            schema: "io-type84-profile-v1",
            saved_at: "2026-11-05T18:21:44",
            fw_version: "1.15",
            rt_precision: 2,
            game_mode: {
                raw_hex: hexOf(raw),
                win_lock: true,
                fn_switch: true,
                sleep_minutes: 5,
                report_rate_code: 4,
                mac_mode: true,
                top_deadzone_mm: 0.12,
                bottom_deadzone_mm: 0.34,
                stability_mode: true,
                auto_calibration: true,
                single_key_wakeup: true
            },
            led_effect: {
                mode: 11, rgb: [1, 2, 3], rgb2: [4, 5, 6], color_mode: 1,
                brightness: 5, speed: 4, direction: 1, effect_mode_type: 2
            },
            custom_led_hex: hexOf(custom),
            keys_base_hex: hexOf(keys),
            keys_fn_hex: hexOf(keys),
            axis_rt_hex: hexOf(rt),
            dks_hex: hexOf(dks),
            macros: [{ macro_id: 2, name: "Combo", steps: [{ key_code: 4, is_press: true, is_mouse: false, delay_ms: 30 }] }]
        },
        null, null, null
    ]
};

const converted = ctx.convertProfileStore(oldStore);
assert.strictEqual(converted.active, 1);
assert.deepStrictEqual(Array.from(converted.names), ["Apex", "Profile 2", "Профиль 3", "Профиль 4"]);
assert.strictEqual(converted.macroNames["2"], "Combo");
const snap = converted.slots[0];
assert.strictEqual(snap.schema, ctx.schemaNew);
assert.deepStrictEqual(JSON.parse(JSON.stringify(snap.game)), {
    gameMode: true, fnSwitch: true, sleepMinutes: 5, keyDelay: 7, reportRateCode: 4,
    systemMode: 1, tftDisplayTime: 9, topDeadzone: 0.12, bottomDeadzone: 0.34,
    stability: 1, autoCalibration: true, singleKeyWakeup: true, pushButtonMode: 3
});
assert.deepStrictEqual(JSON.parse(JSON.stringify(snap.led)), {
    mode: 11, rgb: [1, 2, 3], rgb2: [4, 5, 6], colorMode: 1,
    brightness: 5, speed: 4, direction: 1, effectModeType: 2
});
assert.deepStrictEqual(Array.from(snap.customLed[3]), [10, 20, 30]);
assert.deepStrictEqual(Array.from(snap.keysBase[1]), [2, 0, 41, 0]);
assert.strictEqual(snap.rt.length, 128);
assert.deepStrictEqual(JSON.parse(JSON.stringify(snap.rt[0])), {
    axisType: 1, wholeFast: true, rampage: true, trigger: 10, pressRt: 1, releaseRt: 0.5
});
assert.strictEqual(snap.dks[0].make1, 0.8);
assert.strictEqual(snap.dks[0].make2, 2.6);
assert.deepStrictEqual(Array.from(snap.dks[0].actions), [4, 5, 6, 7]);
assert.strictEqual(snap.dks[0].stages[0][0], "tap");
assert.strictEqual(snap.dks[0].stages[0][1], "hold");
assert.strictEqual(snap.dks[0].stages[1][0], "off");
assert.deepStrictEqual(JSON.parse(JSON.stringify(snap.macros)), [
    { id: 2, name: "Combo", steps: [{ code: 4, press: true, mouse: false, delay: 30 }] }
]);

const oldBackup = ctx.normalizeSnapshot({
    schema: "io-type84-profile-v1",
    saved_at: "2026-10-29T17:04:45",
    rt_precision: 0,
    game_mode: oldStore.profiles[0].game_mode,
    led_effect: oldStore.profiles[0].led_effect,
    custom_led_hex: oldStore.profiles[0].custom_led_hex,
    keys_base_hex: oldStore.profiles[0].keys_base_hex,
    keys_fn_hex: oldStore.profiles[0].keys_fn_hex,
    axis_rt_hex: hexOf(new Uint8Array(1024)),
    dks_hex: hexOf(new Uint8Array(1024)),
    macros: []
}, {});
assert.strictEqual(oldBackup.schema, ctx.schemaNew);
assert.strictEqual(oldBackup.game.keyDelay, 7);

assert.throws(() => ctx.normalizeSnapshot({ schema: "unknown" }, {}), /unsupported schema/);
assert.throws(() => ctx.convertProfileStore({ profiles: [{ schema: "io-type84-profile-v1", keys_base_hex: "zz" }] }), /keys_base_hex/);
assert.throws(() => ctx.normalizeSnapshot({ schema: ctx.schemaNew, keysBase: [] }, {}), /128 rows/);

// A new-format store round-trips untouched.
const newStore = {
    schema: "caelestia-io-type84-profiles-v1",
    active: 0,
    names: ["A", "", "", ""],
    macroNames: { "0": "M" },
    profiles: [snap, null, null, null]
};
const again = ctx.convertProfileStore(newStore);
assert.strictEqual(again.slots[0].schema, ctx.schemaNew);
assert.strictEqual(again.active, 0);
assert.strictEqual(again.macroNames["0"], "M");

console.log("profile format tests: ok");
