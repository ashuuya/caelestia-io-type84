# Caelestia Palette

Палитровый QML-модуль `Caelestia.Palette` для приложений Caelestia, работающих
вне shell. Читает `~/.local/state/caelestia/scheme.json`, отдаёт роли палитры и
те же `layer()` / `alterColour()` / `on()`, что и `services/Colours.qml` shell.
Следит за файлом и перекрашивает приложение без перезапуска, в тёмной и светлой
темах.

Версия: **1.0.0**. Лицензия: **GPL-3.0-or-later**. API заморожен — точный
список членов и правила в [CONTRACT.md](CONTRACT.md), история в
[CHANGELOG.md](CHANGELOG.md).

## Требования

- Quickshell — модуль исполняется внутри него, не в `qmltestrunner`;
- `caelestia-shell >= 2.5.0` — модули `Caelestia.Config` (прозрачность) и
  `Caelestia.Images` (яркость обоев) приходят оттуда;
- действующий `scheme.json`, созданный Caelestia. Своей палитры и fallback у
  модуля нет.

## Установка

Пакетом (Arch, файл из GitHub Releases):

```
sudo pacman -U caelestia-palette-1.0.0-1-any.pkg.tar.zst
```

Из исходников в систему:

```
cmake -B build -S . -DCMAKE_INSTALL_PREFIX=/usr
sudo cmake --install build
```

Без root, в домашний префикс:

```
cmake -B build -S . -DCMAKE_INSTALL_PREFIX=$HOME/.local
cmake --install build
```

В путях импорта QML по умолчанию каталога `~/.local/lib/qt6/qml` нет, поэтому
для user-local установки приложению нужен `QML_IMPORT_PATH`:

```
QML_IMPORT_PATH=$HOME/.local/lib/qt6/qml qs -p /path/to/app
```

## Подключение

```qml
import Caelestia.Palette
```

Минимальное приложение:

```qml
import QtQuick
import Quickshell
import Caelestia.Palette

ShellRoot {
    FloatingWindow {
        implicitWidth: 480
        implicitHeight: 320
        visible: true
        color: CaelestiaPalette.ready
            ? CaelestiaPalette.layer(CaelestiaPalette.colours.surface, 0)
            : "#262626"

        Text {
            anchors.centerIn: parent
            color: CaelestiaPalette.on(CaelestiaPalette.colours.surface)
            font.pixelSize: 20
            text: CaelestiaPalette.ready
                ? `Caelestia Palette — ${CaelestiaPalette.mode}`
                : `Palette error: ${CaelestiaPalette.error}`
        }
    }
}
```

Полный пример со слоями, ролями и счётчиком перезагрузок — `example/shell.qml`.
Запуск против установленного модуля:

```
qs -p example
```

## API

Синглтон `CaelestiaPalette`:

| Имя | Тип | Описание |
|---|---|---|
| `colours` | `var` | объект со всеми ролями `scheme.json`; значения всегда `#rrggbb` в нижнем регистре |
| `mode` | `string` | `"dark"` или `"light"`, из `scheme.json` |
| `ready` | `bool` | палитра загружена и валидна |
| `error` | `string` | причина, если `ready === false`; иначе пусто |
| `wallLuminance` | `real` | яркость текущих обоев из `Caelestia.Images`; меняется и без `changed` |
| `changed()` | сигнал | `scheme.json` перечитан и применён; смена только обоев его не шлёт |

Функции:

| Вызов | Описание |
|---|---|
| `layer(colour, layer)` | `layer === 0` — базовый слой с альфой `transparency.base`; `1..N` — `alterColour()` с альфой `transparency.layers`. При выключенной прозрачности возвращает цвет без изменений. |
| `alterColour(colour, alpha)` | форма SPEC: альфа `alpha`, номер слоя `1` |
| `alterColour(colour, alpha, layer)` | форма shell: альфа `alpha`, явный номер слоя |
| `on(colour)` | контрастный текст: светлый на тёмном, тёмный на светлом |

Коэффициенты и эвристики взяты из `services/Colours.qml` без изменений;
расхождение с shell считается багом. Прозрачность (`enabled` / `base` /
`layers`) берётся из `Caelestia.Config`, поэтому `layer()` ведёт себя так же,
как в shell.

## Ошибки

Если `scheme.json` отсутствует, не читается, невалиден или содержит роль не в
формате 6 hex-символов, модуль не падает и не подставляет цвета:
`ready === false`, в `error` — текст причины, `colours` пуст. Потребитель обязан
показать ошибку. Восстановление файла подхватывается на лету.

## Совместимость

Контракт — [CONTRACT.md](CONTRACT.md). Коротко:

- имена и сигнатуры членов выше не меняются; новые возможности только
  добавляются;
- значения цветов и коэффициенты следуют за shell и могут измениться в
  минорном релизе — это не поломка, а цель модуля;
- версия пакета (`pacman -Q caelestia-palette`) — это номер релиза, а не API;
  `depends>=` в pacman гарантирует только наличие пакета, не совместимость;
- если несовместимое изменение когда-нибудь понадобится, появится второй тип
  `CaelestiaPalette2` рядом, а старый продолжит работать. Заранее этот механизм
  не строится.

Потребитель, зафиксированный на 0.2.0, может продолжать использовать
git-сабмодуль и `import "extern/caelestia-palette"`; контрактом это не является.

## Для агентов

Если по этому файлу пишется приложение:

1. Прочитай `CONTRACT.md` целиком и используй только члены оттуда.
2. Не копируй математику цветов и не заводи своих `layer()`/`on()` — расхождение
   с shell считается багом.
3. Не подставляй fallback-палитру: при `ready === false` покажи `error`.
4. Размеры, шрифты, анимации бери из `Caelestia.Config`, а не из палитры.
5. Приложение должно быть GPL-3.0-совместимым.

## Тесты

```
./tests/run.sh      # в репозитории: фикстуры, математика, перезагрузка
./tests/install.sh  # установка в staging и контракт через QML_IMPORT_PATH
```

Оба набора запускаются внутри Quickshell (`qs -p`), потому что `qmltestrunner`
не видит статически слинкованный плагин Quickshell.

## Лицензия

Caelestia Palette распространяется под GNU General Public License v3.0 или
позднее (GPL-3.0-or-later). Полный текст — в `LICENSE`. Каждый исходный файл
несёт заголовок `SPDX-License-Identifier: GPL-3.0-or-later`. Потребитель должен
быть совместим с GPL-3.0.
