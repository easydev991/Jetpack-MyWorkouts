#!/usr/bin/env python3
"""Отчёт по JUnit XML-результатам.

Использование:
  python3 test_report.py <директория с XML> [--min-tests N]
                         [--fresh-since EPOCH] [--compare DIR]

Коды выхода:
  0 — успех; 1 — упавшие тесты (или XML не найдены);
  2 — тестов меньше --min-tests; 3 — все XML старше --fresh-since;
  4 — тест-каунты отличаются от каталога --compare.
"""

import argparse
import sys
import time
import xml.etree.ElementTree as ET
from pathlib import Path

GREEN = "\033[1;32m"
RED = "\033[1;31m"
RESET = "\033[0m"


def collect_stats(xml_files):
    """Читает XML-файлы и возвращает (total, failed, skipped, failed_tests, class_stats)."""
    total = 0
    failed = 0
    skipped = 0
    failed_tests = []
    class_stats = {}

    for xml_file in xml_files:
        try:
            root = ET.parse(xml_file).getroot()
        except ET.ParseError:
            # ponytail: битый/недописанный XML пропускаем — итог посчитают остальные файлы
            continue
        for testcase in root.findall(".//testcase"):
            class_name = testcase.get("classname") or root.get("name") or xml_file.stem
            stats = class_stats.setdefault(
                class_name, {"total": 0, "failed": 0, "skipped": 0}
            )
            stats["total"] += 1
            total += 1
            # Явные is not None: у Element без детей truthiness = False
            failure = testcase.find("failure")
            if failure is None:
                failure = testcase.find("error")
            if failure is not None:
                # JUnit-семантика Assume: AssumptionViolatedException — это
                # пропуск теста (например, флейвор-гейт в androidTest), а не
                # провал. AGP пишет её в XML элементом <failure>.
                if "AssumptionViolatedException" in (failure.text or ""):
                    skipped += 1
                    stats["skipped"] += 1
                    continue
                failed += 1
                stats["failed"] += 1
                failed_tests.append(f"{class_name}::{testcase.get('name', 'Unknown')}")

    return total, failed, skipped, failed_tests, class_stats


def count_tests(directory: Path) -> int:
    """Суммарное число тестов в каталоге с XML (для --compare)."""
    return collect_stats(list(directory.rglob("*.xml")))[0]


def print_report(total, failed, skipped, failed_tests, class_stats):
    passed = total - failed - skipped

    print("=" * 80)
    print(
        f"{GREEN}✅ СБОРКА УСПЕШНА{RESET}"
        if failed == 0
        else f"{RED}❌ ТЕСТЫ ПРОВАЛИЛИСЬ{RESET}"
    )
    print("=" * 80)
    print()
    print("Статистика тестов:")
    print(f"Всего тестов: {total}")
    print(f"{GREEN}Успешные: {passed}{RESET}")
    if skipped > 0:
        print(f"Пропущенные (Assume): {skipped}")
    if failed > 0:
        print(f"{RED}Упавшие: {failed}{RESET}")
        print(f"{RED}Список упавших тестов:{RESET}")
        for name in failed_tests:
            print(f"  - {name}")
    print()

    print("=" * 80)
    print(f"Статистика по тестовым классам ({len(class_stats)} классов):")
    print("=" * 80)

    # ponytail: Gradle даже для сломанного класса пишет testcase initializationError,
    # так что class_stats здесь пустым не бывает; guard не нужен
    name_width = min(max([len("Класс"), *map(len, class_stats)]), 60)
    header = f"{'Класс':<{name_width}} {'Упало':^8} {'Успешно':^10} {'Всего':^8}"
    print(header)
    print("-" * len(header))

    for class_name, stats in sorted(
        class_stats.items(),
        key=lambda item: (item[1]["failed"], item[1]["total"]),
        reverse=True,
    ):
        failed_str = str(stats["failed"]).center(8)
        passed_str = str(stats["total"] - stats["failed"] - stats["skipped"]).center(10)
        if stats["failed"] > 0:
            failed_str = f"{RED}{failed_str}{RESET}"
        if stats["total"] > stats["failed"]:
            passed_str = f"{GREEN}{passed_str}{RESET}"
        total_str = str(stats["total"]).center(8)
        print(
            f"{class_name[:name_width]:<{name_width}} {failed_str} {passed_str} {total_str}"
        )

    print("=" * 80)


def main():
    parser = argparse.ArgumentParser(
        description="Отчёт по JUnit XML-результатам тестов"
    )
    parser.add_argument("results_dir", help="каталог с XML-результатами")
    parser.add_argument("--min-tests", type=int, metavar="N",
                        help="минимум тестов: меньше — код выхода 2")
    parser.add_argument("--fresh-since", type=float, metavar="EPOCH",
                        help="свежесть: все XML старше метки — код выхода 3")
    parser.add_argument("--compare", metavar="DIR",
                        help="каталог для сверки тест-каунтов: расходится — код выхода 4")
    args = parser.parse_args()

    xml_files = list(Path(args.results_dir).rglob("*.xml"))
    if not xml_files:
        print(f"XML-файлы с результатами тестов не найдены: {args.results_dir}")
        sys.exit(1)

    total, failed, skipped, failed_tests, class_stats = collect_stats(xml_files)
    print_report(total, failed, skipped, failed_tests, class_stats)

    if failed:
        sys.exit(1)
    if args.min_tests is not None and total < args.min_tests:
        print(f"{RED}Тестов ({total}) меньше порога --min-tests {args.min_tests}{RESET}")
        sys.exit(2)
    if args.fresh_since is not None:
        newest = max(path.stat().st_mtime for path in xml_files)
        if newest < args.fresh_since:
            print(
                f"{RED}Все XML старше метки "
                f"{time.strftime('%H:%M:%S', time.localtime(args.fresh_since))} "
                f"— отчёт от предыдущего прогона{RESET}"
            )
            sys.exit(3)
    if args.compare is not None:
        baseline_total = count_tests(Path(args.compare))
        if baseline_total != total:
            print(
                f"{RED}Тест-каунты расходятся: {total} против "
                f"{baseline_total} в {args.compare}{RESET}"
            )
            sys.exit(4)
    sys.exit(0)


if __name__ == "__main__":
    main()
