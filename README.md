# Caelestia IO Type 84

## Что это

**Это вайбкод-проект**: интерфейс и логика написаны в паре с ИИ, без ручного
вылизывания каждой строки. Код открыт, ревью и правки приветствуются.

Caelestia IO Type 84 — нативный конфигуратор магнитной клавиатуры **IO by
Red Square Type 84 Magnetic Pro Wireless**. Окно на QML/Quickshell повторяет
системное окно Caelestia: палитра рабочего стола, токены `Caelestia.Config`,
navigation rail и постоянная дека 84 клавиш. Небольшой демон на C++/Qt6 —
единственный, кто работает с hidraw и протоколом клавиатуры.

Коротко: **демон на hidraw, окно в стиле Caelestia.**

> **Только для Caelestia shell на Hyprland.** Приложение использует QML-модули
> Caelestia (`Caelestia.Config`, `Caelestia.Components`, `Caelestia.Blobs`) и
> палитру из состояния Caelestia. В GNOME, KDE и других оболочках оно не
> поддерживается; без пакета `caelestia-shell` не запустится. Поддержка других
> оболочек не планируется: для неё пришлось бы заменить эти модули и палитру
> своим слоем темы.

## Чем это не является

- не Python-утилита: в рантайме только C++ и QML; оригинальная реализация
  протокола — отдельный эталон и в этот репозиторий не входит;
- не часть Caelestia shell и не его плагин — отдельное приложение на общей палитре;
- не веб-приложение: ни Electron, ни WebView, ни HTML-интерфейса;
- не универсальный конфигуратор: только IO Type 84 с её раскладкой и
  протоколом (VID `0x0C45`);
- не замена штатной утилите производителя для других моделей клавиатур.

Версия 0.22.4: шесть разделов — свитчи, продвинутое, клавиши, макросы,
подсветка, настройки; Rapid Trigger с применением к выбранным клавишам,
мёртвые зоны, калибровка V2 с живым прогрессом по клавишам, DKS, SOCD,
Rapid Snap, Tap-hold, Toggle и пары клавиш, пресеты раскладки, 16 слотов
макросов с памятью и режимами воспроизведения, 20 эффектов подсветки с
палитрой, направлением и поклавишной картой RGB, профили 1–4, резервные
копии JSON, импорт профилей и бэкапов старого Python-приложения, заводской
сброс клавиатуры, захват звука приложения PipeWire с 84-клавишным превью
и интерфейс на русском и английском.

## Зависимости

Целевая система — Arch Linux с Caelestia shell.

- `caelestia-shell` — из AUR; подтягивает `quickshell-git` (команда `qs`),
  `qt6-m3shapes-git` и шрифты Caelestia;
- `qt6-base` — из official, нужны Qt6 Core и Network;
- `base-devel`, `cmake`, `git` — для сборки.

Python в рантайме не используется. Палитра лежит в `extern/caelestia-palette`
обычными файлами: сабмодуль и отдельный пакет палитры не требуются.

## Установка

### Из исходников

```sh
git clone https://github.com/ashuuya/caelestia-io-type84.git
cd caelestia-io-type84
cmake -B build -DCMAKE_BUILD_TYPE=RelWithDebInfo -DCMAKE_INSTALL_PREFIX="$HOME/.local"
cmake --build build -j4
cmake --install build
```

Установка без прав root раскладывает:

- `~/.local/bin/caelestia-io-type84` — обёртка;
- `~/.local/bin/caelestia-io-type84d` — демон;
- `~/.local/bin/caelestia-io-type84ctl` — CLI к демону;
- `~/.local/share/caelestia-io-type84/` — QML, переводы, палитра;
- `~/.local/share/applications/caelestia-io-type84.desktop`;
- `~/.local/share/systemd/user/caelestia-io-type84.service` — unit есть, но
  сам не включается: обёртка проверяет сокет и поднимает демон сама;
- иконку hicolor.

Запуск: `caelestia-io-type84` (или `.desktop`). Повторный запуск возвращает
уже открытое окно. `Ctrl+Q` завершает окно и QML-процесс; крестик только
прячет окно, демон продолжает работать.

Проверки: `ctest --test-dir build --output-on-failure` (анализатор/микс
музыки, конвертер профилей JS и C++, SNI/DBusMenu дымовой тест). `cmake --install` удаляет устаревшие QML-файлы
прошлых установок (`CsFadeListView.qml`, `CsScrollField.qml`,
`PagePerformance.qml`). Табуляция обходит rail, деку, поля и кнопки;
Enter/Space активируют, стрелки работают в деке, слайдере, комбобоксе и
сегментах, Escape закрывает меню и диалог. Постоянные белые обводки фокуса
на элементах убраны — как в Caelestia Shell, клик мышью не оставляет рамку.

## Устройство

| Файл | Назначение |
|---|---|
| `shell.qml` | точка входа, `IpcHandler`, жизненный цикл приложения |
| `MainWindow.qml` | окно, блоб-фон, заголовок, компоновка rail и контента |
| `NavRail.qml` | navigation rail по разделам |
| `KeyDeck.qml` | постоянная дека 84 клавиш: выбор, пресеты, подписи и цвета |
| `PageSwitches.qml` | Rapid Trigger, мёртвые зоны, калибровка V2 |
| `PageKeys.qml` | назначение клавиш Base и Fn, пресеты раскладки |
| `PageAdvanced.qml` | DKS, SOCD, Rapid Snap, Tap-hold, Toggle, пары клавиш |
| `PageMacros.qml` | 16 слотов макросов: запись, память, режим, привязка |
| `PageLighting.qml` | 20 эффектов, палитра, направление, карта RGB, музыка |
| `PageSettings.qml` | системные параметры, профили, копии, сброс, устройство |
| `ProfileStore.qml` | профили 1–4, резервные копии, импорт старого формата, factory-бэкап |
| `daemon/ProfileFormat.cpp` | тот же формат профилей/бэкапов для CLI и трея |
| `Cs*.qml`, `CsConnectedRect.qml` | элементы Material 3 на токенах Caelestia, клавиатура и фокус |
| `AppSettings.qml`, `DaemonClient.qml` | `ui.json` и клиент сокета демона |
| `js/design.js` | документированные константы shell, геометрия деки и таймеры |
| `Colours.qml` | обёртка над `CaelestiaPalette` |
| `daemon/` | discovery hidraw, протокол, опрос, IPC-сервер, CLI, SNI/DBusMenu трей |
| `js/keymap.js` | раскладка 84 клавиш, частоты, назначения |
| `js/assign.js`, `js/hid.js` | сборка назначения клавиши и HID-кодов |
| `js/profile.js` | конвертер старого формата профилей/бэкапов `io-type84-profile-v1` |
| `tests/` | host-тесты анализатора/микса музыки и конвертера профилей |
| `i18n/` | строки интерфейса ru/en и singleton `I18n` |
| `extern/caelestia-palette` | палитра Caelestia (vendored, v1.0.0) |
| `bin/caelestia-io-type84.in` | обёртка запуска |

### Демон и протокол

Демон — единственный писатель в hidraw: второй процесс, читающий те же
отчёты, теряет ответы. Окно и CLI ходят только через Unix-сокет
`$XDG_RUNTIME_DIR/caelestia-io-type84/daemon.sock` (каталог 0700, файл 0600);
без `XDG_RUNTIME_DIR` — `/tmp/caelestia-io-type84-<uid>/daemon.sock`.
Транспорт — JSON-строки через `\n`: запрос `{"id","method","params"}`, ответ
`{"id","result"}` или `{"id","error"}`, события `device` и `calibration`
после `subscribe`.

Методы: `ping`, `status`, `device.refresh`, `device.reset`, `subscribe`,
`game.set`, `keys.get`/`keys.set`/`keys.default`, `led.get`/`led.set`,
`led.custom.get`/`led.custom.set`, `rt.get`/`rt.set`, `dks.get`/`dks.set`,
`calibration.start`/`cancel`/`simulation`, `macro.get`/`macro.set`,
`music.sources`/`start`/`stop`/`get`/`configure`,
`profile.list`/`save`/`load`, `backup.export`/`restore`.

Устройство ищется по `/sys/class/hidraw`, `uevent` и report descriptor:
VID `0x0C45`, донгл `0xFEFE`, проводные `0x80D6`/`0x80D9`; приоритет у
проводного интерфейса. Поддерживаются USB, 2.4G и Bluetooth, включая смену
транспорта на ходу. Обмен — кадры `AA`/`55` с чанком 24 B и таймаутом 650 мс.
Демон опрашивает состояние каждые 30 с (3 с при ошибке) и после смены частоты
опроса до 2 с ждёт новый hidraw, а не отдаёт случайную ошибку. У 2.4G-донгла
вместе с control-узлом открыт и вычитывается stream-узел `0xFF59`: во сне
опрос прекращается, а пробуждение ловится по узлам ввода и wake-пакету.
Транзакции защищены `flock` на `hid.lock` в runtime-каталоге. Демон раз
в секунду сверяет присутствие hidraw-узлов по sysfs (без HID-обмена), поэтому
переключение USB ↔ 2.4G подхватывается за ~1 с, даже если плановый опрос
отложен на 300 с.

Музыка: `music.sources` группирует активные потоки PipeWire по приложению и
исключает собственный захват по `node.name`/`application.name`
(`caelestia-io-type84-music`). `music.start` запускает `pw-cat --record --raw
--latency=50ms --format s16 --rate 16000 --channels 2 --target <id>` для
каждого запущенного потока приложения; PCM потоков непрерывно суммируется
без рваных окон. Анализатор повторяет Python-эталон: 16 полос, Goertzel по
256 сэмплам с окном Ханна на 16 кГц, RMS по 512 стереопарам, порог тишины 38.
Кадры идут в RAM-оверлей на деку 0x32 (USB) или 0x35 (2.4G); `music.get`
и `preview` отдают 84 цвета для превью на деке. Конфиг
`~/.config/caelestia-io-type84/music.json` (при первом запуске читается старый
`~/.config/io-type84/music.json`, включая snake_case-ключи). `autostart`
работает в демоне независимо от открытой страницы. `music.configure` меняет
на ходу эффект, фон, чувствительность и яркость фона. После 2,5 с тишины
захват выключается и возвращается аппаратный эффект. На время сна отправка
кадров и очистка подсветки останавливаются, после пробуждения поток
возобновляется с задержкой 350 мс без перезапуска захвата.

### Окно

`FloatingWindow` без декораций на прозрачном фоне: один блоб-фон
`surfaceContainerLow` — панель навигации слева и тонкая окантовка вокруг
правой области (`BlobGroup`, `BlobInvertedRect`). Размеры от
`Tokens.sizes.nexus`, rail — не шире трети окна, дека и контент одной ширины
по центру правой колонки. Правая область внутри рамки прозрачная, подложка
есть только у карточек `SettingRow`.

Выбор клавиши — ЛКМ, добавить или убрать — `Ctrl` либо ПКМ. Выбор хранится в
`ui.json` и переживает перезапуск. Параметры пишутся сразу; эффект подсветки
применяется кнопкой «Применить эффект», карта RGB — кнопкой «Записать в
клавиатуру». Статус-пилюля показывает транспорт, заряд или сон и точку связи.

IPC-функции: `show`, `hide`, `toggle`, `quit`. Обёртка вызывает
`qs ipc call -- caelestia-io-type84 show`; префикс `--` обязателен, иначе
`show` разбирается как подкоманда `qs ipc`.

### Настройки

`~/.config/caelestia-io-type84/ui.json` — язык, последняя страница, Fn-слой,
выбранные слоты и параметры музыки; пишется атомарно.

`~/.config/caelestia-io-type84/profiles.json` — четыре локальных профиля,
имена (дефолтные имена следуют языку), `macroNames` и `active`. Снимок
хранится в схеме `caelestia-io-type84-snapshot-v1` (camelCase-массивы:
`game`, `led`, `customLed`, `keysBase`, `keysFn`, `rt`, `dks`, `macros` с
именами). RT хранится в миллиметрах, поэтому при применении на устройстве с
другим `rtPrecision` значения пересчитываются демоном в текущий масштаб.

При первом запуске, если нового `profiles.json` ещё нет, читается старый
`~/.config/io-type84/profiles.json` (схема `io-type84-profile-v1`, hex-поля) и
конвертируется в новую без изменения старого файла. Старые JSON-бэкапы и
профили импортируются так же при восстановлении. Эталонный
`factory-initial-backup.json` создаётся при первом запуске: из старого
`~/.config/io-type84/factory-initial-backup.json`, если он есть, иначе
снимком первого подключения клавиатуры.

Бэкапы и экспорт лежат в фиксированной папке
`~/.config/caelestia-io-type84/backups/` (осознанный выбор: список доступен в
UI без системного файлового диалога; импорт — файл из этой папки или
конвертированный старый формат). После применения профиля или бэкапа
открытая страница и дека перерисовываются, `game` читается свежим
`device.refresh`. Старые данные в `~/.config/io-type84/` не удаляются до
подтверждения владельца.

### CLI и трей

`caelestia-io-type84ctl` без аргументов отдаёт JSON `status`; есть и
человеческие подкоманды: `status [--json]`, `battery`, `sleep [мин]`,
`rate [Гц]`, `actuation <мм> [--wasd] [--slots]`, `rt on|off [--press] [--release]`,
`deadzone <верх> <низ>`, `led [--mode ... --brightness ... --speed ... --rgb ... --rainbow ...]`,
`music [status|on|off|list]`, `profile [1..4] [--save] [--name]`, `backup <path>`,
`restore <path>`, `reset <scope> --yes`. Сырой вызов `ctl <method> '<json>'`
сохранён.

Демон сам экспортирует `org.kde.StatusNotifierItem` (`/StatusNotifierItem`) и
`com.canonical.dbusmenu` (`/MenuBar`) под именем `ru.io.Type84.Tray` и
регистрируется в `org.kde.StatusNotifierWatcher` (Caelestia panel). В меню:
статус/заряд/сон, профили 1–4, таймер сна, частота опроса, яркость подсветки,
музыка (вкл/выкл и режимы), открыть приложение и завершить службу.
Правый клик по иконке трея запускает `device.refresh` и обновляет статус в
приложении и меню; фонового частого опроса заряда нет.
Иконка — `caelestia-io-type84` из hicolor. В заголовке и всплывающей
подсказке трея показываются тип подключения, заряд в `%`, признак зарядки,
частота опроса и прошивка; в окне при наведении на пилюлю статуса
открывается карточка с зарядом, зарядкой, транспортом, частотой, прошивкой,
hidraw-узлом и PID. Трей живёт в демоне, поэтому
дренаж 2.4G-stream и sleep gate продолжают работать без окна; если D-Bus
сессии нет, демон просто не экспортирует трей. `caelestia-io-type84d
--no-tray` отключает экспорт.

### Язык

Строки лежат в `i18n/ru.js` и `i18n/en.js`; наборы ключей совпадают.
Новый язык: скопировать `ru.js` в `<код>.js`, перевести значения, импортировать
файл и добавить код в `languages` в `i18n/I18n.qml`. Переключение — на лету,
без перезапуска.

## Лицензия

GPL-3.0-or-later. Полный текст — `LICENSE`. SPDX-заголовок есть в каждом
исходнике.
