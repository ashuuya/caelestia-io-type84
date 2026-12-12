// SPDX-License-Identifier: GPL-3.0-or-later
//
// Physical 84-key layout, 1:1 with docs/reference/io-type84/io_type84/keymap_data.py.
// Widths are in key units; the whole deck is 17.25u = 69 quarter-units.

.pragma library

var rowWidthUnits = 17.25;

var rows = [
    [
        { slot: 0, label: "Esc", hid: 41, width: 1, gap: 0, fn: false },
        { slot: 1, label: "F1", hid: 58, width: 1, gap: 0.25, fn: true },
        { slot: 2, label: "F2", hid: 59, width: 1, gap: 0, fn: true },
        { slot: 3, label: "F3", hid: 60, width: 1, gap: 0, fn: true },
        { slot: 4, label: "F4", hid: 61, width: 1, gap: 0, fn: true },
        { slot: 5, label: "F5", hid: 62, width: 1, gap: 0.25, fn: true },
        { slot: 6, label: "F6", hid: 63, width: 1, gap: 0, fn: true },
        { slot: 7, label: "F7", hid: 64, width: 1, gap: 0, fn: true },
        { slot: 8, label: "F8", hid: 65, width: 1, gap: 0, fn: true },
        { slot: 9, label: "F9", hid: 66, width: 1, gap: 0.25, fn: true },
        { slot: 10, label: "F10", hid: 67, width: 1, gap: 0, fn: true },
        { slot: 11, label: "F11", hid: 68, width: 1, gap: 0, fn: true },
        { slot: 12, label: "F12", hid: 69, width: 1, gap: 0, fn: true },
        { slot: 99, label: "PrtSc", hid: 70, width: 1, gap: 0.25, fn: false },
        { slot: 104, label: "Home", hid: 74, width: 1, gap: 0.25, fn: false },
        { slot: 107, label: "End", hid: 77, width: 1, gap: 0, fn: false },
    ],
    [
        { slot: 16, label: "` ~", hid: 53, width: 1, gap: 0, fn: false },
        { slot: 17, label: "1", hid: 30, width: 1, gap: 0, fn: false },
        { slot: 18, label: "2", hid: 31, width: 1, gap: 0, fn: false },
        { slot: 19, label: "3", hid: 32, width: 1, gap: 0, fn: false },
        { slot: 20, label: "4", hid: 33, width: 1, gap: 0, fn: false },
        { slot: 21, label: "5", hid: 34, width: 1, gap: 0, fn: false },
        { slot: 22, label: "6", hid: 35, width: 1, gap: 0, fn: false },
        { slot: 23, label: "7", hid: 36, width: 1, gap: 0, fn: false },
        { slot: 24, label: "8", hid: 37, width: 1, gap: 0, fn: false },
        { slot: 25, label: "9", hid: 38, width: 1, gap: 0, fn: false },
        { slot: 26, label: "0", hid: 39, width: 1, gap: 0, fn: false },
        { slot: 27, label: "- _", hid: 45, width: 1, gap: 0, fn: false },
        { slot: 28, label: "= +", hid: 46, width: 1, gap: 0, fn: false },
        { slot: 92, label: "Bksp", hid: 42, width: 2, gap: 0, fn: false },
        { slot: 103, label: "Ins", hid: 73, width: 1, gap: 0.25, fn: false },
        { slot: 105, label: "PgUp", hid: 75, width: 1, gap: 0, fn: false },
    ],
    [
        { slot: 32, label: "Tab", hid: 43, width: 1.5, gap: 0, fn: false },
        { slot: 33, label: "Q", hid: 20, width: 1, gap: 0, fn: false },
        { slot: 34, label: "W", hid: 26, width: 1, gap: 0, fn: false },
        { slot: 35, label: "E", hid: 8, width: 1, gap: 0, fn: false },
        { slot: 36, label: "R", hid: 21, width: 1, gap: 0, fn: false },
        { slot: 37, label: "T", hid: 23, width: 1, gap: 0, fn: false },
        { slot: 38, label: "Y", hid: 28, width: 1, gap: 0, fn: false },
        { slot: 39, label: "U", hid: 24, width: 1, gap: 0, fn: false },
        { slot: 40, label: "I", hid: 12, width: 1, gap: 0, fn: false },
        { slot: 41, label: "O", hid: 18, width: 1, gap: 0, fn: false },
        { slot: 42, label: "P", hid: 19, width: 1, gap: 0, fn: false },
        { slot: 43, label: "[ {", hid: 47, width: 1, gap: 0, fn: false },
        { slot: 44, label: "] }", hid: 48, width: 1, gap: 0, fn: false },
        { slot: 60, label: "\\ |", hid: 49, width: 1.5, gap: 0, fn: false },
        { slot: 106, label: "Del", hid: 76, width: 1, gap: 0.25, fn: false },
        { slot: 108, label: "PgDn", hid: 78, width: 1, gap: 0, fn: false },
    ],
    [
        { slot: 48, label: "Caps", hid: 57, width: 1.75, gap: 0, fn: false },
        { slot: 49, label: "A", hid: 4, width: 1, gap: 0, fn: false },
        { slot: 50, label: "S", hid: 22, width: 1, gap: 0, fn: false },
        { slot: 51, label: "D", hid: 7, width: 1, gap: 0, fn: false },
        { slot: 52, label: "F", hid: 9, width: 1, gap: 0, fn: false },
        { slot: 53, label: "G", hid: 10, width: 1, gap: 0, fn: false },
        { slot: 54, label: "H", hid: 11, width: 1, gap: 0, fn: false },
        { slot: 55, label: "J", hid: 13, width: 1, gap: 0, fn: false },
        { slot: 56, label: "K", hid: 14, width: 1, gap: 0, fn: false },
        { slot: 57, label: "L", hid: 15, width: 1, gap: 0, fn: false },
        { slot: 58, label: "; :", hid: 51, width: 1, gap: 0, fn: false },
        { slot: 59, label: "' \"", hid: 52, width: 1, gap: 0, fn: false },
        { slot: 76, label: "Enter", hid: 40, width: 2.25, gap: 0, fn: false },
    ],
    [
        { slot: 64, label: "LShift", hid: 225, width: 2.25, gap: 0, fn: false },
        { slot: 65, label: "Z", hid: 29, width: 1, gap: 0, fn: false },
        { slot: 66, label: "X", hid: 27, width: 1, gap: 0, fn: false },
        { slot: 67, label: "C", hid: 6, width: 1, gap: 0, fn: false },
        { slot: 68, label: "V", hid: 25, width: 1, gap: 0, fn: false },
        { slot: 69, label: "B", hid: 5, width: 1, gap: 0, fn: false },
        { slot: 70, label: "N", hid: 17, width: 1, gap: 0, fn: false },
        { slot: 71, label: "M", hid: 16, width: 1, gap: 0, fn: false },
        { slot: 72, label: ", <", hid: 54, width: 1, gap: 0, fn: false },
        { slot: 73, label: ". >", hid: 55, width: 1, gap: 0, fn: false },
        { slot: 74, label: "/ ?", hid: 56, width: 1, gap: 0, fn: false },
        { slot: 75, label: "RShift", hid: 229, width: 1.75, gap: 0, fn: false },
        { slot: 90, label: "↑", hid: 82, width: 1, gap: 1.25, fn: false },
    ],
    [
        { slot: 80, label: "LCtrl", hid: 224, width: 1.25, gap: 0, fn: false },
        { slot: 81, label: "Win", hid: 227, width: 1.25, gap: 0, fn: false },
        { slot: 82, label: "LAlt", hid: 226, width: 1.25, gap: 0, fn: false },
        { slot: 83, label: "Space", hid: 44, width: 6.25, gap: 0, fn: false },
        { slot: 84, label: "RAlt", hid: 230, width: 1, gap: 0, fn: false },
        { slot: 85, label: "Fn", hid: 175, width: 1, gap: 0, fn: false },
        { slot: 87, label: "RCtrl", hid: 228, width: 1, gap: 0, fn: false },
        { slot: 88, label: "←", hid: 80, width: 1, gap: 1.25, fn: false },
        { slot: 89, label: "↓", hid: 81, width: 1, gap: 0, fn: false },
        { slot: 91, label: "→", hid: 79, width: 1, gap: 0, fn: false },
    ],
];

var all = [];
for (var r = 0; r < rows.length; ++r) {
    for (var c = 0; c < rows[r].length; ++c) {
        var key = rows[r][c];
        key.row = r;
        key.col = c;
        all.push(key);
    }
}

var bySlot = {};
for (var i = 0; i < all.length; ++i)
    bySlot[all[i].slot] = all[i];

var wasd = [34, 49, 50, 51];
var numbers = [17, 18, 19, 20, 21, 22, 23, 24, 25, 26];
var modifiers = [32, 48, 64, 75, 80, 81, 82, 84, 87];
var allSlots = all.map(function (k) { return k.slot; });
var fRow = all.filter(function (k) { return k.fn; }).map(function (k) { return k.slot; });

var switchNames = {
    0: "Стандартный магнитный свитч",
    1: "Magnet King",
    2: "Gateron Jade Pro",
    6: "Магнитный кристалл",
    9: "Panda Magnetic",
    15: "Cloud Smoke"
};

var lightingModes = [
    { code: 0, name: "Выключено", nameEn: "Off" },
    { code: 1, name: "Статический", nameEn: "Static" },
    { code: 2, name: "Одиночная вспышка", nameEn: "Single flash" },
    { code: 3, name: "Затухание", nameEn: "Fade" },
    { code: 4, name: "Звёзды", nameEn: "Stars" },
    { code: 5, name: "Снег", nameEn: "Snow" },
    { code: 6, name: "Цветение", nameEn: "Bloom" },
    { code: 7, name: "Дыхание", nameEn: "Breathing" },
    { code: 8, name: "Спектральный цикл", nameEn: "Spectrum cycle" },
    { code: 9, name: "Волна", nameEn: "Wave" },
    { code: 10, name: "Линии", nameEn: "Lines" },
    { code: 11, name: "Плыть", nameEn: "Flow" },
    { code: 12, name: "Вихрь", nameEn: "Vortex" },
    { code: 13, name: "Готовность", nameEn: "Ready" },
    { code: 14, name: "Импульс", nameEn: "Pulse" },
    { code: 15, name: "Круги", nameEn: "Circles" },
    { code: 16, name: "Поток", nameEn: "Stream" },
    { code: 17, name: "Хребты", nameEn: "Ridges" },
    { code: 18, name: "Дождь", nameEn: "Rain" },
    { code: 19, name: "Маятник", nameEn: "Pendulum" },
    { code: 128, name: "Пользовательский", nameEn: "Custom" }
];

var reportRates = [125, 250, 500, 1000, 2000, 4000, 8000];
var sleepPresets = [1, 3, 5, 10, 15, 30, 0];

function key(slot) {
    return bySlot[slot] || null;
}

function labels(slots) {
    var out = [];
    for (var i = 0; i < slots.length; ++i) {
        var k = bySlot[slots[i]];
        if (k)
            out.push(k.label);
    }
    return out;
}
