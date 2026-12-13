---
name: ios-localization
description: Правильно работай с локализацией в iOS-приложении (SwiftUI-MyWorkouts): единый String(localized:), String Catalog, добавление новых ключей ru/en.
---

# Локализация iOS (SwiftUI-MyWorkouts)

## When to Use

- Добавляешь новый текст UI в iOS-части (Screens/, Components/, ViewModels/, Utilities/, Services/)
- Работаешь с `Localizable.xcstrings` (добавление/переименование/удаление ключей)
- Локализуешь ошибки и системные сообщения на iOS
- Конвертируешь код из Android-порта (строки `R.string.*`)

## Единый API — String(localized:)

Пользовательский UI-текст в iOS-коде получается только через
`String(localized:)`. `NSLocalizedString` не используется.

```swift
// Обычная строка
String(localized: "entry_field_comment")

// В SwiftUI Text строка-результат оборачивается в Text
Text(String(localized: "appearance_title"))

// Динамический ключ (свойство enum/модели: labelKey, hintKey, titleKey)
Text(String(localized: String.LocalizationValue(tab.labelKey)))

// Строка с подстановкой аргументов (без вариантов числительного)
String(format: String(localized: "overview_legend_percent"), Int(percent))
```

Исключение — строки `Info.plist` (`CFBundleDisplayName`, `CFBundleName`): их
читают из `Bundle.main.object(forInfoDictionaryKey:)` в `MoreScreen.swift`
(свойство `appDisplayName`), перевод лежит в `InfoPlist.xcstrings`; в
`String(localized:)` их не переводи.

Голый литерал в любом UI-вызове (`Text(...)`, `TextField(...)`, `Button(...)`,
`Label(...)`, `Picker(...)`, `.navigationTitle(...)`) Xcode извлечёт в каталог как
не-snake_case ключ — пользовательский текст так не пиши. Исключения — служебные
автоизвлечённые ключи каталога «» (от `Picker("", …)` и `TextField("", …)` —
пустая/скрытая лейбла) и «🔥» (от `Text("🔥")` — эмодзи-иконка без перевода);
они не образец именования, новые такие ключи не заводи.

## Числительные (plurals)

Ключ со счётчиком — plural-ключ (`variations.plural` в каталоге). Форматировать
только через `String.localizedStringWithFormat` — он выбирает форму по правилам
локали; `String(format:)` берёт одну строку и русскую форму ломает.

```swift
// plural-ключ: форма one/few/many/other (ru), one/other (en)
String.localizedStringWithFormat(String(localized: "entry_duration_hours"), Int(hours))
```

Примеры plural-ключей каталога: `entry_duration_hours`, `overview_streak_days`,
`overview_streak_days_in_a_row`, `overview_unit_reps`, `a11y_activity_heatmap`.

JSON plural-записи: `stringUnit` лежит **внутри каждой формы**, а не на уровне
языка, как в обычном ключе:

```json
"entry_duration_hours" : {
  "extractionState" : "manual",
  "localizations" : {
    "en" : {
      "variations" : {
        "plural" : {
          "one" : {
            "stringUnit" : {
              "state" : "translated",
              "value" : "%lld hour"
            }
          },
          "other" : {
            "stringUnit" : {
              "state" : "translated",
              "value" : "%lld hours"
            }
          }
        }
      }
    },
    "ru" : {
      "variations" : {
        "plural" : {
          "few" : {
            "stringUnit" : {
              "state" : "translated",
              "value" : "%lld часа"
            }
          },
          "many" : {
            "stringUnit" : {
              "state" : "translated",
              "value" : "%lld часов"
            }
          },
          "one" : {
            "stringUnit" : {
              "state" : "translated",
              "value" : "%lld час"
            }
          },
          "other" : {
            "stringUnit" : {
              "state" : "translated",
              "value" : "%lld часа"
            }
          }
        }
      }
    }
  }
}
```

Набор форм: ru — one/few/many/other, en — one/other. Скрипт дрейфа проверяет
только набор имён форм, вложенность `stringUnit` — нет; сверяй руками.

## Локализованные ошибки

Ошибка приходит кодом/результатом, строка выбирается в месте показа:

```swift
// Screens/Overview/AppDataScreen.swift
private func resultMessage(_ result: AppDataResult) -> String {
    switch result {
    case .exported: String(localized: "backup_created")
    case .errorInvalidFile: String(localized: "error_invalid_backup")
    default: String(localized: "error_import_failed")
    }
}
```

`LocalizedError` в проекте не используется (`rg -n 'LocalizedError' --type swift` → 0) —
не заводи параллельный механизм ошибок.

## Каталог строк

- Основная таблица: `SwiftUI-MyWorkouts/SwiftUI-MyWorkouts/SupportingFiles/Localizable.xcstrings`
  (путь от корня репозитория; sourceLanguage **ru**; en — дополнительный перевод).
- Вторая таблица: `SwiftUI-MyWorkouts/SwiftUI-MyWorkouts/SupportingFiles/InfoPlist.xcstrings`
  (sourceLanguage **en**) — строки из `Info.plist`: `CFBundleDisplayName` и
  `CFBundleName` (читает MoreScreen.swift, свойство `appDisplayName`) и заголовок быстрого действия
  (`Add workout` — это значение `UIApplicationShortcutItemTitle`, а не имя
  plist-ключа). Ключи там как в Info.plist, не snake_case.
- Ключи — snake_case, в нижнем регистре (паритет Android `strings.xml`).
  Исключения — служебные автоизвлечённые ключи «» и «🔥», они не образец именования;
  новые не-snake_case ключи в каталоге недопустимы.
- Новый ключ добавляй **сразу в обеих локалях** (ru — источник, en — перевод),
  значения лаконичные; сохраняй Xcode-форматирование файла (« : »-разделители).
- Устаревший ключ удаляй вместе с кодом, который его использовал; непокрытый
  гейтом (`make lint-ios-l10n`, отчёт «ключи без ссылок») ловит дрейф (см. «Проверка»).
- Ключ, отсутствующий в каталоге, отобразится пользователю как литерал ключа —
  проверяй дрейф скриптом из «Проверка», сборка в Xcode гарантии не даёт.

### Как добавить ключ (Localizable.xcstrings)

1. Выбери snake_case-ключ.
2. Впиши JSON-запись в `Localizable.xcstrings` в обеих локалях
   (`extractionState: "manual"`, `stringUnit` со `state: "translated"`):

```json
"my_new_key" : {
  "extractionState" : "manual",
  "localizations" : {
    "en" : {
      "stringUnit" : {
        "state" : "translated",
        "value" : "..."
      }
    },
    "ru" : {
      "stringUnit" : {
        "state" : "translated",
        "value" : "..."
      }
    }
  }
}
```

3. В коде — только `String(localized: "my_new_key")`, литерал недопустим.
4. Ключ со счётчиком — через `variations.plural` (см. «Числительные»).
5. Динамические ключи (собираются из `String.LocalizationValue(...)` или из
   switch-выражения) сборка в каталог не добавит — заводи их руками, пунктом 2.

### Как добавить ключ (InfoPlist.xcstrings)

Таблица устроена иначе: sourceLanguage **en**, у всех записей есть `comment`,
`extractionState: "extracted_with_value"` — у `CFBundleDisplayName` и
`CFBundleName` (у `Add workout` его нет), у `CFBundleName` ещё
`shouldTranslate: false` и только en (переводить не нужно). Ключ — либо имя
plist-ключа (`CFBundleDisplayName`), либо значение (`Add workout`).

```json
"Add workout" : {
  "comment" : "Quick action title (UIApplicationShortcutItemTitle)",
  "localizations" : {
    "en" : {
      "stringUnit" : {
        "state" : "new",
        "value" : "Add workout"
      }
    },
    "ru" : {
      "stringUnit" : {
        "state" : "translated",
        "value" : "Добавить тренировку"
      }
    }
  }
}
```

`CFBundleDisplayName`/`CFBundleName` в `Localizable.xcstrings` не живут — их
перевод только здесь.

## Границы с `:shared`

- Строки из `:shared` через каталог не локализуются: имена 13 стандартных
  упражнений лежат ru/en-словарями в
  `shared/src/iosMain/kotlin/com/myworkouts/data/db/StandardExercises.kt`,
  тексты доменных исключений — русские литералы в `:shared`.
- Ошибки из `:shared` мапятся в enum → ключ на экране (см. «Локализованные ошибки»).
- Паритет с Android `strings.xml` неполный (26 android-ключей в каталоге
  отсутствуют) — не добавляй в каталог ключи, которые iOS не читает, и не жди
  паритета 1:1.

## Проверка

Все команды раздела — из корня репозитория.

- Перед коммитом Swift-части — `make format-ios` **и** `make lint-ios-l10n`.
- `NSLocalizedString` ловит swiftlint (custom_rule `nslocalizedstring_banned`
  в `.swiftlint.yml`, pre-push блокирует ошибки) — rg-поиск ниже остаётся
  для диагностики.
- Массовая смена обращений к строкам — компиляция (сборка/тесты), поиск хвостов:
  `rg -n 'NSLocalizedString' --type swift` → 0 совпадений.
- Голые литералы в UI (все места автоизвлечения Xcode):

```bash
rg -n '\b(Text|TextField|Label|Button|Picker|Section|Menu|Toggle)\(\s*"|\.(navigationTitle|alert|confirmationDialog)\(\s*"' --type swift --glob '!**/*UITests/**'
```

  Каждое совпадение — либо исключение из «Единого API» (эмодзи-иконка, пустая
  лейбла `Picker("", …)`/`TextField("", …)`), либо литерал в `#if DEBUG`-превью
  (такие Xcode извлекает только для превью — в каталог приложения они не
  попадают). Любое другое совпадение — новый мусорный ключ.
- Не-snake_case ключи каталога и протухшие ключи (без ссылок в коде) —
  ловит `make lint-ios-l10n` (отчёты «ключи не в snake_case», служебные «» и «🔥»
  разрешены, и «ключи без ссылок»; allowlist скрипта — для расхождений эвристики
  символа с генерацией Xcode и системных ключей, только с причиной).
- Дрейф ключей (в коде есть, в каталоге нет; нет перевода ru+en; неполный набор
  plural-форм) — тот же гейт (`make lint-ios-l10n`). Ключ — первый позиционный
  аргумент `localized:` (литерал без интерполяции); тернарник и перенос строки
  считаются, а `comment:`/`table:`/`bundle:` — нет; тест-таргеты не сканируются:

```bash
python3 -I .agents/skills/ios-localization/scripts/check_xcstrings_drift.py
```

  Скрипт сам находит корень репозитория (вверх от своего каталога — работает и
  по абсолютному пути из любого cwd), печатает пять отчётов и возвращает код 1,
  если дрейф найден (`--help` — описание интерфейса; навык скопирован в сторону —
  укажи `--root`).

Голые литералы в UI — единственная оставшаяся ручная `rg`-проверка (блок выше):
гейт её не покрывает, потому что легитимные срабатывания (эмодзи-иконки,
пустые лейблы `Picker("", …)`, литералы в `#if DEBUG`-превью) требуют
человеческой оценки — автоматика давала бы ложные тревоги на каждый чек.
