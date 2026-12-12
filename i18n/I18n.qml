// SPDX-License-Identifier: GPL-3.0-or-later
//
// Language state. shell.qml keeps it in sync with ui.json.

pragma Singleton

import QtQuick
import "ru.js" as Ru
import "en.js" as En

QtObject {
    id: root

    readonly property var languages: [
        { value: "ru", text: "Русский" },
        { value: "en", text: "English" }
    ]

    property string language: "ru"

    readonly property var tables: ({
        ru: Ru.strings,
        en: En.strings
    })

    function t(key, a, b, c) {
        let text = root.tables[root.language] && root.tables[root.language][key] !== undefined ? root.tables[root.language][key] : root.tables.ru[key];
        if (text === undefined)
            return key;
        if (a !== undefined)
            text = text.replace("%1", a);
        if (b !== undefined)
            text = text.replace("%2", b);
        if (c !== undefined)
            text = text.replace("%3", c);
        return text;
    }

    function setLanguage(code) {
        root.language = code === "en" ? "en" : "ru";
    }
}
