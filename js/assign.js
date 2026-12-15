// SPDX-License-Identifier: GPL-3.0-or-later
//
// Assignment data ported from the reference Python app: HID key names,
// modifier bits, consumer usages, mouse actions and firmware functions.

.pragma library

var modifierBits = [
    { mask: 0x01, label: "LCtrl" },
    { mask: 0x02, label: "LShift" },
    { mask: 0x04, label: "LAlt" },
    { mask: 0x08, label: "Win" },
    { mask: 0x10, label: "RCtrl" },
    { mask: 0x20, label: "RShift" },
    { mask: 0x40, label: "RAlt" }
];

var hidNames = {
    0: "—", 4: "A", 5: "B", 6: "C", 7: "D", 8: "E", 9: "F", 10: "G", 11: "H",
    12: "I", 13: "J", 14: "K", 15: "L", 16: "M", 17: "N", 18: "O", 19: "P",
    20: "Q", 21: "R", 22: "S", 23: "T", 24: "U", 25: "V", 26: "W", 27: "X",
    28: "Y", 29: "Z",
    30: "1", 31: "2", 32: "3", 33: "4", 34: "5", 35: "6", 36: "7", 37: "8",
    38: "9", 39: "0",
    40: "Enter", 41: "Esc", 42: "Backspace", 43: "Tab", 44: "Space",
    45: "- _", 46: "= +", 47: "[ {", 48: "] }", 49: "\\ |", 50: "# ~",
    51: "; :", 52: "' \"", 53: "` ~", 54: ", <", 55: ". >", 56: "/ ?",
    57: "CapsLock",
    58: "F1", 59: "F2", 60: "F3", 61: "F4", 62: "F5", 63: "F6",
    64: "F7", 65: "F8", 66: "F9", 67: "F10", 68: "F11", 69: "F12",
    70: "PrintScreen", 71: "ScrollLock", 72: "Pause", 73: "Insert",
    74: "Home", 75: "PageUp", 76: "Delete", 77: "End", 78: "PageDown",
    79: "→", 80: "←", 81: "↓", 82: "↑",
    83: "NumLock", 84: "Num /", 85: "Num *", 86: "Num -", 87: "Num +",
    88: "Num Enter", 89: "Num 1", 90: "Num 2", 91: "Num 3", 92: "Num 4",
    93: "Num 5", 94: "Num 6", 95: "Num 7", 96: "Num 8", 97: "Num 9",
    98: "Num 0", 99: "Num .",
    101: "Menu/App",
    104: "F13", 105: "F14", 106: "F15", 107: "F16", 108: "F17", 109: "F18",
    110: "F19", 111: "F20", 112: "F21", 113: "F22", 114: "F23", 115: "F24",
    175: "Fn",
    224: "LCtrl", 225: "LShift", 226: "LAlt", 227: "LWin",
    228: "RCtrl", 229: "RShift", 230: "RAlt", 231: "RWin"
};

var consumers = [
    { value: 0x00B5, ru: "Следующий трек", en: "Next track" },
    { value: 0x00B6, ru: "Предыдущий трек", en: "Previous track" },
    { value: 0x00B7, ru: "Стоп", en: "Stop" },
    { value: 0x00CD, ru: "Пауза / Воспр.", en: "Play / pause" },
    { value: 0x00E2, ru: "Без звука", en: "Mute" },
    { value: 0x00E9, ru: "Громкость +", en: "Volume up" },
    { value: 0x00EA, ru: "Громкость −", en: "Volume down" },
    { value: 0x006F, ru: "Яркость +", en: "Brightness up" },
    { value: 0x0070, ru: "Яркость −", en: "Brightness down" },
    { value: 0x0183, ru: "Медиаплеер", en: "Media player" },
    { value: 0x018A, ru: "Почта", en: "Mail" },
    { value: 0x0192, ru: "Калькулятор", en: "Calculator" },
    { value: 0x0194, ru: "Мой компьютер", en: "My computer" },
    { value: 0x0221, ru: "Поиск", en: "Search" },
    { value: 0x0223, ru: "Домой (браузер)", en: "Browser home" },
    { value: 0x0224, ru: "Назад", en: "Back" },
    { value: 0x0225, ru: "Вперёд", en: "Forward" },
    { value: 0x0226, ru: "Остановить загрузку", en: "Stop loading" },
    { value: 0x0227, ru: "Обновить", en: "Refresh" },
    { value: 0x022A, ru: "Избранное", en: "Favourites" }
];

var mouseActions = [
    { sub: 1, val: 1, ru: "ЛКМ (левая кнопка)", en: "Left click" },
    { sub: 1, val: 2, ru: "ПКМ (правая кнопка)", en: "Right click" },
    { sub: 1, val: 4, ru: "СКМ (средняя кнопка)", en: "Middle click" },
    { sub: 1, val: 8, ru: "Назад (боковая 4)", en: "Back (side 4)" },
    { sub: 1, val: 16, ru: "Вперёд (боковая 5)", en: "Forward (side 5)" },
    { sub: 3, val: 1, ru: "Колесо вверх", en: "Wheel up" },
    { sub: 3, val: 255, ru: "Колесо вниз", en: "Wheel down" }
];

var funcs = [
    { id: 0, ru: "Fn (модификатор слоя)", en: "Fn (layer modifier)" },
    { id: 1, ru: "Сброс к заводским настройкам", en: "Factory reset" },
    { id: 2, ru: "Bluetooth канал 1", en: "Bluetooth channel 1" },
    { id: 3, ru: "Bluetooth канал 2", en: "Bluetooth channel 2" },
    { id: 4, ru: "Bluetooth канал 3", en: "Bluetooth channel 3" },
    { id: 5, ru: "Переподключение 2.4G", en: "Reconnect 2.4G" },
    { id: 6, ru: "Переключение F-ряда", en: "F-row switch" },
    { id: 7, ru: "Проверка заряда", en: "Battery check" },
    { id: 8, ru: "Режим Windows", en: "Windows mode" },
    { id: 9, ru: "Режим macOS", en: "macOS mode" },
    { id: 10, ru: "Режим Android", en: "Android mode" },
    { id: 11, ru: "Следующий эффект", en: "Next effect" },
    { id: 12, ru: "Смена цвета подсветки", en: "Next lighting colour" },
    { id: 13, ru: "Яркость подсветки +", en: "Brightness up" },
    { id: 14, ru: "Яркость подсветки −", en: "Brightness down" },
    { id: 15, ru: "Скорость подсветки +", en: "Speed up" },
    { id: 16, ru: "Скорость подсветки −", en: "Speed down" },
    { id: 17, ru: "Вкл / выкл подсветку", en: "Toggle lighting" },
    { id: 18, ru: "Alt + Tab", en: "Alt + Tab" },
    { id: 19, ru: "Win + E", en: "Win + E" },
    { id: 20, ru: "Win + Tab", en: "Win + Tab" },
    { id: 21, ru: "Win + H", en: "Win + H" },
    { id: 22, ru: "Блокировка Win", en: "Win lock" },
    { id: 23, ru: "Эффект боковой подсветки", en: "Side lighting effect" },
    { id: 24, ru: "Цвет боковой подсветки", en: "Side lighting colour" },
    { id: 25, ru: "Яркость боковой подсветки", en: "Side brightness" },
    { id: 26, ru: "Скорость боковой подсветки", en: "Side speed" },
    { id: 31, ru: "Проводной режим USB", en: "Wired USB mode" },
    { id: 32, ru: "Направление эффекта", en: "Effect direction" },
    { id: 45, ru: "Пробуждение (1 / 2 нажатия)", en: "Wake (single / double press)" },
    { id: 48, ru: "Поменять LCtrl и CapsLock", en: "Swap LCtrl and CapsLock" },
    { id: 51, ru: "Эффект подсветки +", en: "Next effect" },
    { id: 52, ru: "Эффект подсветки −", en: "Previous effect" },
    { id: 53, ru: "Win + D", en: "Win + D" },
    { id: 71, ru: "Свой свет 1", en: "Custom light 1" },
    { id: 72, ru: "Свой свет 2", en: "Custom light 2" },
    { id: 73, ru: "Экстремальное энергосбережение", en: "Extreme power saving" },
    { id: 76, ru: "Точность RT", en: "RT precision" },
    { id: 83, ru: "Выкл боковую подсветку", en: "Side lighting off" },
    { id: 93, ru: "Белая подсветка", en: "White lighting" },
    { id: 94, ru: "Скриншот (Win+Shift+S)", en: "Screenshot (Win+Shift+S)" },
    { id: 102, ru: "Вкл / выкл SOCD", en: "Toggle SOCD" },
    { id: 103, ru: "Сброс подсветки", en: "Lighting reset" },
    { id: 109, ru: "Переключение Win / Mac", en: "Windows / macOS switch" },
    { id: 116, ru: "Поменять WASD и стрелки", en: "Swap WASD and arrows" },
    { id: 121, ru: "Игровой режим", en: "Game mode" },
    { id: 144, ru: "Блокировка клавиатуры", en: "Keyboard lock" },
    { id: 146, ru: "Win + L", en: "Win + L" },
    { id: 150, ru: "Смена частоты опроса", en: "Polling rate switch" },
    { id: 153, ru: "Ручная калибровка", en: "Manual calibration" },
    { id: 156, ru: "Смена системы Win / Mac", en: "Windows / macOS switch" },
    { id: 176, ru: "Вкл / выкл боковую подсветку", en: "Toggle side lighting" },
    { id: 183, ru: "Вкл / выкл DKS", en: "Toggle DKS" },
    { id: 200, ru: "Профиль 1", en: "Profile 1" },
    { id: 201, ru: "Профиль 2", en: "Profile 2" },
    { id: 202, ru: "Профиль 3", en: "Profile 3" },
    { id: 203, ru: "Профиль 4", en: "Profile 4" },
    { id: 234, ru: "Ctrl + C", en: "Ctrl + C" },
    { id: 235, ru: "Ctrl + V", en: "Ctrl + V" },
    { id: 236, ru: "Ctrl + S", en: "Ctrl + S" },
    { id: 253, ru: "Выключить всю подсветку", en: "All lighting off" }
];

function hidOptions(lang) {
    return Object.keys(hidNames)
        .map(code => Number(code))
        .sort((a, b) => a - b)
        .map(code => ({ value: String(code), text: `${hidNames[code]} (HID ${code})` }));
}

function consumerLabel(usage, lang) {
    const found = consumers.find(item => item.value === usage);
    return found ? (lang === "ru" ? found.ru : found.en) : `0x${Number(usage).toString(16)}`;
}

function mouseLabel(sub, val, lang) {
    const found = mouseActions.find(item => item.sub === sub && item.val === val);
    return found ? (lang === "ru" ? found.ru : found.en) : `${sub}, ${val}`;
}

function funcLabel(id, lang) {
    const found = funcs.find(item => item.id === id);
    return found ? (lang === "ru" ? found.ru : found.en) : String(id);
}

function consumerOptions(lang) {
    return consumers.map(item => ({ value: String(item.value), text: lang === "ru" ? item.ru : item.en }));
}

function mouseOptions(lang) {
    return mouseActions.map(item => ({
        value: `${item.sub}:${item.val}`,
        text: lang === "ru" ? item.ru : item.en
    }));
}

function funcOptions(lang) {
    return funcs.map(item => ({ value: String(item.id), text: lang === "ru" ? item.ru : item.en }));
}

function keyboardBinding(hid, mask) {
    return [2, mask & 0xFF, hid & 0xFF, 0];
}

function consumerBinding(usage) {
    return [3, usage & 0xFF, (usage >> 8) & 0xFF, 0];
}

function mouseBinding(sub, val) {
    return [1, sub & 0xFF, val & 0xFF, 0];
}

function funcBinding(id) {
    return [13, (id >> 16) & 0xFF, (id >> 8) & 0xFF, id & 0xFF];
}

function isDefault(binding) {
    return !binding || (binding[0] === 0 && binding[1] === 0 && binding[2] === 0 && binding[3] === 0);
}

// Short badge shown under the key label on the deck, as in the reference app.
function badge(binding, lang) {
    if (isDefault(binding))
        return "";
    const page = binding[0];
    if (page === 2) {
        const key = hidNames[binding[2]] || String(binding[2]);
        if (!binding[1])
            return key.slice(0, 9);
        const mods = modifierBits.filter(bit => binding[1] & bit.mask).map(bit => bit.label.replace(/^L/, ""));
        return (mods.join("+") + "+" + key).slice(0, 9);
    }
    if (page === 3)
        return lang === "ru" ? "Медиа" : "Media";
    if (page === 1)
        return lang === "ru" ? "Мышь" : "Mouse";
    if (page === 6)
        return "M" + (binding[1] + 1);
    if (page === 8)
        return "DKS";
    if (page === 9)
        return "MT";
    if (page === 10)
        return "TGL";
    if (page === 11)
        return "SOCD";
    if (page === 12)
        return "RS";
    if (page === 13)
        return "Fn";
    return "";
}
