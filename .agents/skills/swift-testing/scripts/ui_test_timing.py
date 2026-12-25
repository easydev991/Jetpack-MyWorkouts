#!/usr/bin/env python3
r"""Замер времени UI-тестов iOS по .xcresult и бюджет скорости.

Запуск (из корня репозитория; абсолютный путь к скрипту работает из любого
каталога):
    python3 -I .agents/skills/swift-testing/scripts/ui_test_timing.py <путь>.xcresult

Данные — `xcrun xcresulttool get test-results summary`, `tests` и
`activities` (по вызову на каждый UI-тест). Печатает отчёт: время прогона,
суммы unit/UI, топ-20 UI-тестов по длительности, число и суммарное время
ожиданий «Waiting …», медианную паузу до первого опроса. Код возврата 1 —
UI дольше --max-ui-seconds или медианная пауза больше --max-wait-gap,
0 — в бюджете, 2 — бандл не читается.

Разбор JSON — чистые функции над словарями (bundle_cases, wait_stats,
build_report), тестируются без xcresulttool.
"""
import argparse
import json
import pathlib
import statistics
import subprocess
import sys

UNIT_BUNDLE = "Unit test bundle"
UI_BUNDLE = "UI test bundle"
TEST_CASE = "Test Case"
WAITING_PREFIX = "Waiting "
TOP_LIMIT = 20


def walk(nodes: list[dict]):
    """Прямой обход дерева узлов (children)."""
    for node in nodes:
        yield node
        yield from walk(node.get("children", []))


def bundle_cases(tests: dict, bundle_type: str) -> list[dict]:
    """Тест-кейсы (Test Case) одного типа бандла — unit или UI."""
    return [
        case
        for bundle in walk(tests.get("testNodes", []))
        if bundle.get("nodeType") == bundle_type
        for case in walk(bundle.get("children", []))
        if case.get("nodeType") == TEST_CASE
    ]


def case_seconds(case: dict) -> float:
    """Время теста: своё либо сумма потомков (у параметризованного — Arguments)."""
    own = case.get("durationInSeconds")
    if own is not None:
        return own
    return sum(child.get("durationInSeconds", 0) for child in case.get("children", []))


def case_id(case: dict) -> str:
    return case.get("nodeIdentifier") or case.get("nodeIdentifierURL", case.get("name", ""))


def wait_stats(activities: list[dict]) -> list[tuple[float, float | None]]:
    """Ожидания «Waiting …» одного прогона теста: (длительность, пауза до первого опроса).

    Времени конца у активности нет, поэтому длительность — до начала следующей
    активности после поддерева ожидания (тест идёт последовательно), у последней
    в прогоне — до начала её последнего потомка. Пауза — до начала первого
    потомка; без потомков — None.
    """
    flat = []  # (глубина, активность) в порядке прямого обхода
    stack = [(node, 0) for node in reversed(activities)]
    while stack:
        node, depth = stack.pop()
        flat.append((depth, node))
        stack.extend((child, depth + 1) for child in reversed(node.get("childActivities", [])))
    stats = []
    for i, (depth, node) in enumerate(flat):
        start = node.get("startTime")
        if not node.get("title", "").startswith(WAITING_PREFIX) or start is None:
            continue
        next_i = i + 1
        while next_i < len(flat) and flat[next_i][0] > depth:
            next_i += 1
        following = flat[min(next_i, len(flat) - 1)][1].get("startTime")
        children = node.get("childActivities", [])
        first_poll = children[0].get("startTime") if children else None
        duration = max(0.0, following - start) if following is not None else 0.0
        stats.append((duration, None if first_poll is None else first_poll - start))
    return stats


def build_report(summary: dict, tests: dict, activities: dict) -> dict:
    """Отчёт по JSON summary и tests; activities — ответы activities по id UI-тестов."""
    unit = bundle_cases(tests, UNIT_BUNDLE)
    ui = bundle_cases(tests, UI_BUNDLE)
    waits = [
        stats
        for case in ui
        for run in activities.get(case_id(case), {}).get("testRuns", [])
        for stats in wait_stats(run.get("activities", []))
    ]
    gaps = [gap for _, gap in waits if gap is not None]
    return {
        "title": summary.get("title", ""),
        "run_seconds": summary.get("finishTime", 0) - summary.get("startTime", 0),
        "unit_count": len(unit),
        "unit_seconds": sum(map(case_seconds, unit)),
        "ui_count": len(ui),
        "ui_seconds": sum(map(case_seconds, ui)),
        "top": sorted(((case_seconds(case), case_id(case)) for case in ui), reverse=True)[:TOP_LIMIT],
        "wait_count": len(waits),
        "wait_seconds": sum(duration for duration, _ in waits),
        "wait_gap_median": statistics.median(gaps) if gaps else None,
    }


def overruns(report: dict, max_ui_seconds: float, max_wait_gap: float) -> list[str]:
    """Превышения бюджета — пустой список, если прогон укладывается."""
    breaches = []
    if report["ui_seconds"] > max_ui_seconds:
        breaches.append(f"UI {report['ui_seconds']:.1f} с > {max_ui_seconds:g} с")
    median = report["wait_gap_median"]
    if median is not None and median > max_wait_gap:
        breaches.append(f"медианная пауза {median:.2f} с > {max_wait_gap:g} с")
    return breaches


def format_report(report: dict, max_ui_seconds: float, max_wait_gap: float) -> str:
    median = report["wait_gap_median"]
    median_text = "—" if median is None else f"{median:.2f} с"
    lines = [
        f"{report['title']}: прогон {report['run_seconds']:.0f} с",
        f"unit-тесты: {report['unit_count']}, сумма {report['unit_seconds']:.1f} с",
        f"UI-тесты: {report['ui_count']}, сумма {report['ui_seconds']:.1f} с (бюджет {max_ui_seconds:g} с)",
        f"ожидания «Waiting …»: {report['wait_count']}, суммарно {report['wait_seconds']:.1f} с; "
        f"медианная пауза до первого опроса {median_text} (бюджет {max_wait_gap:g} с)",
        f"топ-{len(report['top'])} UI-тестов по длительности:",
        *[f"  {seconds:7.1f} с  {name}" for seconds, name in report["top"]],
    ]
    return "\n".join(lines)


def run_xcrun(command: str, *args: str) -> dict:
    """`xcrun xcresulttool get test-results <command>` → JSON; сбой — ValueError."""
    proc = subprocess.run(
        ["xcrun", "xcresulttool", "get", "test-results", command, *args], capture_output=True, text=True
    )
    if proc.returncode != 0:
        raise ValueError(f"xcresulttool get test-results {command}: {proc.stderr.strip() or proc.stdout.strip()}")
    return json.loads(proc.stdout)


def load_bundle(path: pathlib.Path) -> dict:
    """Читает бандл: summary, tests и activities каждого UI-теста."""
    if not path.is_dir():
        raise ValueError(f"бандл не найден: {path}")
    common = ("--path", str(path))
    summary = run_xcrun("summary", *common)
    tests = run_xcrun("tests", *common, "--compact")
    ui_cases = bundle_cases(tests, UI_BUNDLE)
    activities = {case_id(case): run_xcrun("activities", *common, "--test-id", case_id(case)) for case in ui_cases}
    return {"summary": summary, "tests": tests, "activities": activities}


def main(argv=None, load=load_bundle) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("xcresult", type=pathlib.Path, help="путь к .xcresult")
    parser.add_argument(
        "--max-ui-seconds", type=float, default=420, help="бюджет суммы времени UI-тестов, с (по умолчанию %(default)g)"
    )
    parser.add_argument(
        "--max-wait-gap", type=float, default=0.5, help="бюджет медианной паузы до первого опроса, с (по умолчанию %(default)g)"
    )
    args = parser.parse_args(argv)
    try:
        data = load(args.xcresult.expanduser())
        report = build_report(**data)
    except ValueError as error:  # некорректный JSON — тоже ValueError
        print(f"не удалось прочитать бандл {args.xcresult}: {error}", file=sys.stderr)
        return 2
    breaches = overruns(report, args.max_ui_seconds, args.max_wait_gap)
    print(format_report(report, args.max_ui_seconds, args.max_wait_gap))
    if breaches:
        print("бюджет превышен: " + "; ".join(breaches))
    return int(bool(breaches))


if __name__ == "__main__":
    raise SystemExit(main())
