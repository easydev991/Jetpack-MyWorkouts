# Мои тренировки для iOS

- Нативное приложение «Мои тренировки» поверх общего Kotlin Multiplatform-ядра [`:shared`](../shared): домен и data-слой общие с Android-версией, UI — платформенный
- Приложение работает полностью офлайн — все данные хранятся локально на устройстве
- Функциональность приложения описана в [корневом README](../README.md)

## Начало работы

1. Клонируйте репозиторий
2. Требования: Xcode 27+, JDK 17 (gradle-фаза сборки ядра), fastlane (для скриншотов)
3. Все команды доступны через корневой `Makefile`, список — `make help`

Основные цели iOS:

- `make ios-build` — сборка: xcframework ядра (`:shared`) + Debug-сборка приложения
- `make ios-test` — тесты: unit (Swift Testing) + UI (XCUITest)
- `make format-ios` — форматирование Swift-кода (swiftformat)
- `make ios-screenshots` — скриншоты ru/en

## Структура

- `SwiftUI-MyWorkouts/` — исходники приложения: экраны (`Screens/`), вью-модели (`ViewModels/`), сервисы телеметрии и review-флоу (`Services/`), утилиты (`Utilities/`); ресурсы — в `SupportingFiles/` (Info.plist, локализованные строки, каталог ассетов, launch-сториборд)
- `SwiftUI-MyWorkoutsTests/` — unit-тесты (Swift Testing)
- `SwiftUI-MyWorkoutsUITests/` — UI-тесты (XCUITest)

## Скриншоты

Скриншоты снимаются в локалях ru и en:

```shell
make ios-screenshots
```

Набор пишется в `fastlane/screenshots/{ru,en-US}/` и в репозитории не хранится (каталог в `.gitignore`).
