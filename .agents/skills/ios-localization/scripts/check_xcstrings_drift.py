#!/usr/bin/env python3
r"""Проверка дрейфа локализации iOS: ключи в коде против каталога Localizable.xcstrings.

Запуск (из корня репозитория):
    python3 -I .agents/skills/ios-localization/scripts/check_xcstrings_drift.py

Корень репозитория скрипт ищет сам — вверх от своего каталога (папка
SwiftUI-MyWorkouts/SwiftUI-MyWorkouts), поэтому абсолютный путь работает из
любого cwd. Если навык скопирован в сторону (например в ~/.zcode/skills/),
корень не найдётся — укажи --root <путь к репозиторию>.

Печатает три отчёта: ключи из кода без записи в каталоге; ключи без перевода
ru+en; plural-ключи с неполным набором форм. Код возврата 1, если что-то найдено,
0 — если дрейфа нет.

Ключ — первый позиционный аргумент `localized:` (литерал без интерполяции);
именованные аргументы `comment:`/`table:`/`bundle:` и литералы с \( … ) — не
ключи. Тест-таргеты (Tests/UITests) не сканируются. Чек односторонний: ключи
каталога, которые больше не используются в коде, не ищутся — чисти их вручную.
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
    test_dirs = {"SwiftUI-MyWorkoutsTests", "SwiftUI-MyWorkoutsUITests"}
    for path in root.glob(SWIFT_GLOB):
        if test_dirs & set(path.parts):
            continue
        for arg in FIRST_ARG_PATTERN.findall(path.read_text()):
            used |= {lit for lit in LITERAL_PATTERN.findall(arg) if "\\(" not in lit}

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

    print("в коде, но нет в каталоге:", missing or "—")
    print("в коде, но нет перевода ru+en:", no_loc or "—")
    print("plural без полного набора форм:", sorted(bad_plural) or "—")
    return 1 if (missing or no_loc or bad_plural) else 0


if __name__ == "__main__":
    raise SystemExit(main())
