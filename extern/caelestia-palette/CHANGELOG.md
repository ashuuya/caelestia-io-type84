# Changelog

## [1.0.0] — 2026-12-08

Первый релиз, который ставится в систему. API заморожен: см. `CONTRACT.md`.

### Добавлено

- `CMakeLists.txt`: установка модуля в `lib/qt6/qml/Caelestia/Palette` и
  документации в `share/doc/caelestia-palette`.
- `packaging/aur/PKGBUILD`: пакет `caelestia-palette`, зависимость
  `caelestia-shell>=2.5.0`.
- `CONTRACT.md` — нормативный контракт API.
- `tests/contract/` — проверка контракта на установленном модуле.
- `tests/install.sh` — установка в staging-префикс и прогон контракта через
  `QML_IMPORT_PATH`.

### Изменено

- Подключение — `import Caelestia.Palette`; пример переведён на него.
- `PaletteMath` объявлен `internal`: публичным контрактом не является.
- Версия в `qmldir` — `1.0` (номер серии API, не пакета).

### Исправлено

- `alterColour(colour, alpha)` использовал второй аргумент как номер слоя,
  хотя `SPEC` и `README` описывали его как альфу. Теперь — альфа, слой `1`.

## [0.2.0] — 2026-12-05

- Синглтон переименован из `Palette` в `CaelestiaPalette` (breaking), импорт —
  без пространства имён.
- Роли нормализуются в нижний регистр hex и валидируются; битая роль —
  `ready=false` с причиной.
- Тесты: невалидный JSON, битая роль, смена только обоев.

## [0.1.0] — 2026-11-30

- Первый релиз: модуль `Caelestia.Palette`, чтение `scheme.json`, `layer()`,
  `alterColour()`, `on()`, слежение за файлом, тесты внутри Quickshell.
