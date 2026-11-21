# Мои тренировки для iOS

- Нативное приложение «Мои тренировки» поверх общего Kotlin Multiplatform-ядра [`:shared`](../shared): домен и data-слой общие с Android-версией, UI — платформенный
- Приложение работает полностью офлайн — все данные хранятся локально на устройстве
- Функциональность приложения описана в [корневом README](../README.md)

## Начало работы

1. Клонируйте репозиторий
2. Требования: Xcode 27+, JDK 17 (gradle-фаза сборки ядра), fastlane (для скриншотов)
3. Положите `GoogleService-Info.plist` из [Firebase-консоли](https://console.firebase.google.com) в `SwiftUI-MyWorkouts/SwiftUI-MyWorkouts/` (файл не коммитится; без него сборка проходит, но запуск падает на старте — паритет эталона)
4. Все команды доступны через корневой `Makefile`, список — `make help`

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

Маркетплейс-набор (сценарии и demo-данные — паритет Android-скриншотов) снимается в локалях ru и en:

```shell
make ios-screenshots
```

Набор хранится в репозитории: `fastlane/screenshots/{ru,en-US}/<устройство>-<N>-<имя>.png`. Ниже — ru-набор.

### iPhone

| Список тренировок | Создание записи | Новая запись | Статистика за неделю | Рекорды | Активность |
| --- | --- | --- | --- | --- | --- |
| <img src="../fastlane/screenshots/ru/iPhone 15 Pro Max-1-workouts-list.png" alt="Список тренировок"> | <img src="../fastlane/screenshots/ru/iPhone 15 Pro Max-2-create-new-entry.png" alt="Создание записи"> | <img src="../fastlane/screenshots/ru/iPhone 15 Pro Max-3-new-entry-saved.png" alt="Новая запись"> | <img src="../fastlane/screenshots/ru/iPhone 15 Pro Max-4-week-stats.png" alt="Статистика за неделю"> | <img src="../fastlane/screenshots/ru/iPhone 15 Pro Max-5-records-per-set.png" alt="Рекорды"> | <img src="../fastlane/screenshots/ru/iPhone 15 Pro Max-6-activity-screen.png" alt="Активность"> |

### iPad

| Список тренировок | Создание записи | Новая запись | Статистика за неделю | Рекорды | Активность |
| --- | --- | --- | --- | --- | --- |
| <img src="../fastlane/screenshots/ru/iPad Pro (12.9-inch) (6th generation)-1-workouts-list.png" alt="Список тренировок"> | <img src="../fastlane/screenshots/ru/iPad Pro (12.9-inch) (6th generation)-2-create-new-entry.png" alt="Создание записи"> | <img src="../fastlane/screenshots/ru/iPad Pro (12.9-inch) (6th generation)-3-new-entry-saved.png" alt="Новая запись"> | <img src="../fastlane/screenshots/ru/iPad Pro (12.9-inch) (6th generation)-4-week-stats.png" alt="Статистика за неделю"> | <img src="../fastlane/screenshots/ru/iPad Pro (12.9-inch) (6th generation)-5-records-per-set.png" alt="Рекорды"> | <img src="../fastlane/screenshots/ru/iPad Pro (12.9-inch) (6th generation)-6-activity-screen.png" alt="Активность"> |
