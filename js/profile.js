// SPDX-License-Identifier: GPL-3.0-or-later
//
// Profile storage formats. The Python app stored hex-encoded EEPROM blocks
// (io-type84-profile-v1); this app stores decoded arrays. Both are accepted
// when loading profiles and backups so old data survives the port.

.pragma library

var schemaNew = "caelestia-io-type84-snapshot-v1";
var schemaOld = "io-type84-profile-v1";

function fail(message) {
    throw new Error(message);
}

function hexBytes(hex, expectedBytes, field) {
    if (typeof hex !== "string")
        fail(`${field}: hex string expected`);
    const text = hex.trim();
    if (!/^[0-9a-fA-F]*$/.test(text) || text.length !== expectedBytes * 2)
        fail(`${field}: expected ${expectedBytes * 2} hex digits`);
    const bytes = [];
    for (let i = 0; i < text.length; i += 2)
        bytes.push(parseInt(text.slice(i, i + 2), 16));
    return bytes;
}

function round3(value) {
    return Math.round(value * 1000) / 1000;
}

function decodeCustomLed(hex) {
    const bytes = hexBytes(hex, 512, "custom_led_hex");
    const colors = [];
    for (let i = 0; i < 128; ++i)
        colors.push([0, 0, 0]);
    for (let i = 0; i < 128; ++i) {
        const off = i * 4;
        const ledId = bytes[off];
        const idx = ledId < 128 && (ledId !== 0 || i === 0) ? ledId : i;
        colors[idx] = [bytes[off + 1], bytes[off + 2], bytes[off + 3]];
    }
    return colors;
}

function decodeKeyMatrix(hex, field) {
    const bytes = hexBytes(hex, 512, field);
    const rows = [];
    for (let slot = 0; slot < 128; ++slot) {
        const off = slot * 4;
        rows.push([bytes[off], bytes[off + 1], bytes[off + 2], bytes[off + 3]]);
    }
    return rows;
}

function decodeAxisRt(hex, precision) {
    const bytes = hexBytes(hex, 1024, "axis_rt_hex");
    const p = Number(precision || 0);
    const rtScale = p > 0 ? 1000 : 100;
    const trigScale = p === 2 ? 1000 : 100;
    const entries = [];
    for (let slot = 0; slot < 128; ++slot) {
        const off = slot * 8;
        const flags = bytes[off + 1];
        const trigRaw = bytes[off + 2] | (bytes[off + 3] << 8);
        const pressRaw = bytes[off + 4] | (bytes[off + 5] << 8);
        const releaseRaw = bytes[off + 6] | (bytes[off + 7] << 8);
        entries.push({
            axisType: bytes[off],
            wholeFast: (flags & 0x01) !== 0,
            rampage: (flags & 0x02) !== 0,
            trigger: round3(trigRaw / trigScale),
            pressRt: round3(pressRaw / rtScale),
            releaseRt: round3(releaseRaw / rtScale)
        });
    }
    return entries;
}

function decodeDksTable(hex) {
    const bytes = hexBytes(hex, 1024, "dks_hex");
    const entries = [];
    for (let slot = 0; slot < 64; ++slot) {
        const off = slot * 16;
        const stages = [];
        for (let st = 0; st < 4; ++st)
            stages.push(["off", "off", "off", "off"]);
        for (let st = 0; st < 4; ++st) {
            const bits = bytes[off + 12 + st];
            for (let act = 0; act < 4; ++act) {
                const tap = (bits & (1 << act)) !== 0;
                const hold = (bits & (1 << (act + 4))) !== 0;
                stages[st][act] = hold ? "hold" : tap ? "tap" : "off";
            }
        }
        entries.push({
            make1: bytes[off] ? bytes[off] / 10 : 0.8,
            make2: bytes[off + 1] ? bytes[off + 1] / 10 : 2.6,
            break1: bytes[off + 2] ? bytes[off + 2] / 10 : 2.6,
            break2: bytes[off + 3] ? bytes[off + 3] / 10 : 0.8,
            actions: [bytes[off + 5], bytes[off + 7], bytes[off + 9], bytes[off + 11]],
            stages: stages
        });
    }
    return entries;
}

function convertGame(old) {
    const src = old || {};
    let raw = null;
    if (typeof src.raw_hex === "string" && src.raw_hex.length === 112)
        raw = hexBytes(src.raw_hex, 56, "game_mode.raw_hex");
    return {
        gameMode: src.win_lock === true,
        fnSwitch: src.fn_switch === true,
        sleepMinutes: Number(src.sleep_minutes ?? 0),
        keyDelay: raw ? raw[4] : Number(src.key_delay ?? 0),
        reportRateCode: Number(src.report_rate_code ?? 0),
        systemMode: src.mac_mode === true ? 1 : 0,
        tftDisplayTime: raw ? raw[7] : 0,
        topDeadzone: Number(src.top_deadzone_mm ?? 0),
        bottomDeadzone: Number(src.bottom_deadzone_mm ?? 0),
        stability: src.stability_mode === true ? 1 : 0,
        autoCalibration: src.auto_calibration === true,
        singleKeyWakeup: src.single_key_wakeup === true,
        pushButtonMode: raw ? raw[16] : 0
    };
}

function convertLed(old) {
    const src = old || {};
    return {
        mode: Number(src.mode ?? 0),
        rgb: (src.rgb || [0, 0, 0]).slice(0, 3).map(Number),
        rgb2: (src.rgb2 || [0, 0, 0]).slice(0, 3).map(Number),
        colorMode: Number(src.color_mode ?? 0),
        brightness: Number(src.brightness ?? 0),
        speed: Number(src.speed ?? 0),
        direction: Number(src.direction ?? 0),
        effectModeType: Number(src.effect_mode_type ?? 0)
    };
}

function convertMacros(list, macroNames) {
    return (list || []).map(item => {
        const id = Number(item.macro_id ?? item.id ?? 0);
        const name = item.name || (macroNames && macroNames[String(id)]) || "";
        const steps = (item.steps || []).map(step => ({
            code: Number(step.key_code ?? step.code ?? 0),
            press: step.is_press !== undefined ? step.is_press === true : step.press !== false,
            mouse: step.is_mouse !== undefined ? step.is_mouse === true : step.mouse === true,
            delay: Number(step.delay_ms ?? step.delay ?? 20)
        }));
        return { id: id, name: String(name), steps: steps };
    });
}

function convertOldSnapshot(data, macroNames) {
    if (!data || data.schema !== schemaOld)
        fail("unsupported snapshot schema");
    const precision = Number(data.rt_precision ?? 0);
    const snapshot = {
        schema: schemaNew,
        savedAt: String(data.saved_at || ""),
        fwVersion: String(data.fw_version || ""),
        rtPrecision: precision
    };
    if (data.game_mode)
        snapshot.game = convertGame(data.game_mode);
    if (data.led_effect)
        snapshot.led = convertLed(data.led_effect);
    if (data.custom_led_hex)
        snapshot.customLed = decodeCustomLed(data.custom_led_hex);
    if (data.keys_base_hex)
        snapshot.keysBase = decodeKeyMatrix(data.keys_base_hex, "keys_base_hex");
    if (data.keys_fn_hex)
        snapshot.keysFn = decodeKeyMatrix(data.keys_fn_hex, "keys_fn_hex");
    if (data.axis_rt_hex)
        snapshot.rt = decodeAxisRt(data.axis_rt_hex, precision);
    if (data.dks_hex)
        snapshot.dks = decodeDksTable(data.dks_hex);
    if (data.macros)
        snapshot.macros = convertMacros(data.macros, macroNames);
    return snapshot;
}

function normalizeSnapshot(data, macroNames) {
    if (!data || typeof data !== "object")
        fail("snapshot is not an object");
    if (data.schema === schemaOld)
        return convertOldSnapshot(data, macroNames);
    if (data.schema !== schemaNew)
        fail(`unsupported schema: ${data.schema || "none"}`);
    if (data.keysBase && (!Array.isArray(data.keysBase) || data.keysBase.length !== 128))
        fail("keysBase must contain 128 rows");
    if (data.keysFn && (!Array.isArray(data.keysFn) || data.keysFn.length !== 128))
        fail("keysFn must contain 128 rows");
    if (data.rt && (!Array.isArray(data.rt) || data.rt.length !== 128))
        fail("rt must contain 128 entries");
    if (data.dks && (!Array.isArray(data.dks) || data.dks.length !== 64))
        fail("dks must contain 64 entries");
    if (data.customLed && (!Array.isArray(data.customLed) || data.customLed.length !== 128))
        fail("customLed must contain 128 colors");
    return data;
}

function convertProfileStore(data) {
    if (!data || (data.schema && data.schema !== "caelestia-io-type84-profiles-v1")
        && !Array.isArray(data.profiles))
        fail("not a profile file");
    const names = [];
    const sourceNames = Array.isArray(data.profile_names) ? data.profile_names
        : Array.isArray(data.names) ? data.names : [];
    for (let i = 0; i < 4; ++i)
        names.push(sourceNames[i] === undefined ? "" : String(sourceNames[i] || ""));
    const macroNames = {};
    const sourceMacros = data.macro_names || data.macroNames || {};
    for (const key in sourceMacros)
        macroNames[String(Number(key))] = String(sourceMacros[key]);
    const profiles = Array.isArray(data.profiles) ? data.profiles : [];
    const slots = [];
    for (let i = 0; i < 4; ++i) {
        const item = profiles[i];
        slots.push(item ? normalizeSnapshot(item, macroNames) : null);
    }
    const active = Number(data.active_profile ?? data.active ?? 0);
    return {
        active: Math.max(0, Math.min(3, isNaN(active) ? 0 : active)),
        names: names,
        macroNames: macroNames,
        slots: slots
    };
}
