#!/usr/bin/env python3
r"""Проверка дрейфа локализации iOS: ключи в коде против каталога Localizable.xcstrings.

Запуск (из корня репозитория):
    python3 -I .agents/skills/ios-localization/scripts/check_xcstrings_drift.py

Корень репозитория скрипт ищет сам — вверх от своего каталога (папка
SwiftUI-MyWorkouts/SwiftUI-MyWorkouts), поэтому абсолютный путь работает из
любого cwd. Если навык скопирован в сторону (например в ~/.zcode/skills/),
корень не найдётся — укажи --root <путь к репозиторию>.

Печатает пять отчётов: ключи из кода без записи в каталоге; ключи без перевода
ru+en; plural-ключи с неполным набором форм; ключи каталога не в snake_case
(служебные «» и «🔥» разрешены); ключи каталога без ссылок в коде. Код возврата 1,
если что-то найдено, 0 — если дрейфа нет.

Ключ — первый позиционный аргумент `localized:` (литерал без интерполяции);
именованные аргументы `comment:`/`table:`/`bundle:` и литералы с \( … ) — не
ключи. Тест-таргеты (Tests/UITests) не сканируются. Чек двусторонний: ключ
каталога считается используемым, если его литерал лежит где-то в Swift-коде
(в том числе вне вызова `String(localized:)` — динамические ключи) или в коде
есть символ вида `.camelCaseКлюч`.
"""
import argparse
import json
import pathlib
import re

IOS_DIR = pathlib.Path("SwiftUI-MyWorkouts/SwiftUI-MyWorkouts")
CATALOG_REL = IOS_DIR / "SupportingFiles/Localizable.xcstrings"
SWIFT_GLOB = "SwiftUI-MyWorkouts/**/*.swift"
# Ключ — первый позиционный аргумент localized: (до запятой верхнего уровня):
# тернарник и перенос строки считаются, comment:/table:/bundle: — нет.
STRING_TOKEN = r'"(?:[^"\\]|\\.)*"'
FIRST_ARG_PATTERN = re.compile(rf'String\(\s*localized:\s*((?:[^,"()]|{STRING_TOKEN}|\([^()]*\))*)')
LITERAL_PATTERN = re.compile(r'"((?:[^"\\]|\\.)*)"')
# Ключ каталога не в snake_case: латиница-цифры-подчёркивание в нижнем регистре.
SNAKE_CASE_PATTERN = re.compile(r"[a-z0-9_]+")
# Разрешённые не-snake_case ключи: служебные «» (пустой лейбл) и «🔥» (иконка).
SNAKE_CASE_EXCEPTIONS = {"", "🔥"}
# Ключи каталога без ссылок, которые не сообщаются (причина обязательна):
# a11y_open_overview / a11y_overview_settings — используются символом
# .a11YOpenOverview/.a11YOverviewSettings (MainScreen.swift:230, OverviewScreen.swift:182),
# эвристика ключ→символ даёт a11yOpen... (Xcode капитализирует букву после цифры);
# app_name — системный ключ (InfoPlist, не в коде приложения).
ALLOWLIST = {
    "a11y_open_overview": "используется символом .a11YOpenOverview — эвристика символа расходится с Xcode",
    "a11y_overview_settings": "используется символом .a11YOverviewSettings — эвристика символа расходится с Xcode",
    "app_name": "системный ключ (InfoPlist), в коде приложения не встречается",
}


def strip_swift_comments(text: str) -> str:
    """Убирает // и /* */ комментарии, не трогая содержимое строковых литералов."""
    out = []
    i = 0
    n = len(text)
    while i < n:
        ch = text[i]
        if ch == '"':  # строковый литерал — копируем как есть, с экранированиями
            out.append(ch)
            i += 1
            while i < n:
                out.append(text[i])
                if text[i] == "\\":
                    if i + 1 < n:
                        out.append(text[i + 1])
                        i += 2
                    continue
                if text[i] == '"':
                    i += 1
                    break
                i += 1
            continue
        if text.startswith("//", i):
            end = text.find("\n", i)
            i = n if end == -1 else end  # перевод строки сохраняем
            continue
        if text.startswith("/*", i):
            end = text.find("*/", i + 2)
            i = n if end == -1 else end + 2
            out.append(" ")
            continue
        out.append(ch)
        i += 1
    return "".join(out)


def key_symbol(key: str) -> str:
    # shortcut: эвристика snake_case→camelCase расходится с генерацией Xcode
    # на сегментах с цифрами (a11y → a11Y...); расхождение лечится ALLOWLIST с причиной.
    return "".join(part.capitalize() if i else part for i, part in enumerate(key.split("_")))


def key_used(key: str, swift_text: str) -> bool:
    """Ключ используется: литералом в Swift (в т.ч. вне localized:-вызова) или символом .camelCase."""
    if re.search(rf'"{re.escape(key)}"(?![A-Za-z0-9_])', swift_text):
        return True
    return bool(re.search(rf"\.{re.escape(key_symbol(key))}(?![A-Za-z0-9_])", swift_text))


def find_root(start: pathlib.Path) -> pathlib.Path | None:
    """Ближайший предок, в котором лежит папка iOS-приложения."""
    for parent in (start, *start.parents):
        if (parent / IOS_DIR).is_dir():
            return parent
    return None


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--root", type=pathlib.Path, help="корень репозитория (по умолчанию ищется вверх от скрипта)")
    args = parser.parse_args()

    if args.root:
        root = args.root.expanduser().resolve()
    else:
        root = find_root(pathlib.Path(__file__).resolve().parent)
        if root is None:
            parser.error("не найден корень репозитория вверх от скрипта — укажи --root <репозиторий>")
    catalog_path = root / CATALOG_REL
    if not catalog_path.is_file():
        parser.error(f"каталог не найден: {catalog_path}")
    try:
        catalog = json.loads(catalog_path.read_text())["strings"]
    except json.JSONDecodeError as error:
        parser.error(f"в каталоге {catalog_path} некорректный JSON: {error}")

    used = set()
    swift_chunks = []
    test_dirs = {"SwiftUI-MyWorkoutsTests", "SwiftUI-MyWorkoutsUITests"}
    for path in root.glob(SWIFT_GLOB):
        if test_dirs & set(path.parts):
            continue
        text = strip_swift_comments(path.read_text())
        swift_chunks.append(text)
        for arg in FIRST_ARG_PATTERN.findall(text):
            used |= {lit for lit in LITERAL_PATTERN.findall(arg) if "\\(" not in lit}
    swift_text = "\n".join(swift_chunks)

    not_snake = sorted(k for k in catalog if k not in SNAKE_CASE_EXCEPTIONS and not SNAKE_CASE_PATTERN.fullmatch(k))
    unused = sorted(
        k
        for k in catalog
        if k not in ALLOWLIST and not key_used(k, swift_text)
    )

    missing = sorted(key for key in used if key not in catalog)
    no_loc = sorted(
        key for key in used if key in catalog and not {"en", "ru"} <= set(catalog[key].get("localizations", {}))
    )
    bad_plural = []
    for key, value in catalog.items():
        for lang, loc in value.get("localizations", {}).items():
            forms = set(loc.get("variations", {}).get("plural", {}))
            if not forms:
                continue
            need = {"one", "few", "many", "other"} if lang == "ru" else {"one", "other"}
            if not need <= forms:
                bad_plural.append(f"{key}[{lang}]")

    print("в коде, но нет в каталоге:", ", ".join(missing) or "—")
    print("в коде, но нет перевода ru+en:", ", ".join(no_loc) or "—")
    print("plural без полного набора форм:", ", ".join(sorted(bad_plural)) or "—")
    print("ключи не в snake_case:", ", ".join(not_snake) or "—")
    print("ключи без ссылок:", ", ".join(unused) or "—")
    return 1 if (missing or no_loc or bad_plural or not_snake or unused) else 0


if __name__ == "__main__":
    raise SystemExit(main())
