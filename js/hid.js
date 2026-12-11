// SPDX-License-Identifier: GPL-3.0-or-later
//
// Qt key -> HID usage id for macro recording. Shifted characters map to the
// unshifted usage; modifier presses are recorded as separate steps.

.pragma library

var chars = {
    "`": 53, "~": 53,
    "1": 30, "!": 30, "2": 31, "@": 31, "3": 32, "#": 32, "4": 33, "$": 33,
    "5": 34, "%": 34, "6": 35, "^": 35, "7": 36, "&": 36, "8": 37, "*": 37,
    "9": 38, "(": 38, "0": 39, ")": 39,
    "-": 45, "_": 45, "=": 46, "+": 46,
    "[": 47, "{": 47, "]": 48, "}": 48, "\\": 49, "|": 49,
    ";": 51, ":": 51, "'": 52, "\"": 52,
    ",": 54, "<": 54, ".": 55, ">": 55, "/": 56, "?": 56,
    " ": 44,
    "й": 20, "ц": 26, "у": 8, "к": 21, "е": 23, "н": 28, "г": 24, "ш": 12,
    "щ": 18, "з": 19, "х": 47, "ъ": 48, "ф": 4, "ы": 22, "в": 7, "а": 9,
    "п": 10, "р": 11, "о": 13, "л": 14, "д": 15, "ж": 51, "э": 52, "я": 29,
    "ч": 27, "с": 6, "м": 25, "и": 5, "т": 17, "ь": 16, "б": 54, "ю": 55
};

function hidForText(text) {
    if (!text)
        return -1;
    const ch = text.charAt(0);
    if (chars[ch] !== undefined)
        return chars[ch];
    const lower = ch.toLowerCase();
    if (chars[lower] !== undefined)
        return chars[lower];
    const upper = ch.toUpperCase();
    if (upper.length === 1 && upper >= "A" && upper <= "Z")
        return upper.charCodeAt(0) - 65 + 4;
    return -1;
}

function hidForQtKey(key, text) {
    switch (key) {
    case 0x01000000: return 41;  // Escape
    case 0x01000001: return 43;  // Tab
    case 0x01000003: return 42;  // Backspace
    case 0x01000004: return 40;  // Return
    case 0x01000005: return 40;  // Enter
    case 0x01000006: return 73;  // Insert
    case 0x01000007: return 76;  // Delete
    case 0x01000008: return 72;  // Pause
    case 0x01000009: return 70;  // Print
    case 0x01000010: return 74;  // Home
    case 0x01000011: return 77;  // End
    case 0x01000012: return 80;  // Left
    case 0x01000013: return 82;  // Up
    case 0x01000014: return 79;  // Right
    case 0x01000015: return 81;  // Down
    case 0x01000016: return 75;  // PageUp
    case 0x01000017: return 78;  // PageDown
    case 0x01000020: return 225; // Shift
    case 0x01000021: return 224; // Control
    case 0x01000022: return 227; // Meta
    case 0x01000023: return 226; // Alt
    case 0x01001103: return 230; // AltGr
    case 0x01000024: return 57;  // CapsLock
    case 0x01000025: return 83;  // NumLock
    case 0x01000026: return 71;  // ScrollLock
    case 0x01000030: return 58;  // F1
    case 0x01000031: return 59;
    case 0x01000032: return 60;
    case 0x01000033: return 61;
    case 0x01000034: return 62;
    case 0x01000035: return 63;
    case 0x01000036: return 64;
    case 0x01000037: return 65;
    case 0x01000038: return 66;
    case 0x01000039: return 67;
    case 0x0100003a: return 68;
    case 0x0100003b: return 69;
    default:
        break;
    }

    if (key >= 0x41 && key <= 0x5a)
        return key - 0x41 + 4;
    if (key >= 0x31 && key <= 0x39)
        return key - 0x31 + 30;
    if (key === 0x30)
        return 39;
    return hidForText(text);
}
