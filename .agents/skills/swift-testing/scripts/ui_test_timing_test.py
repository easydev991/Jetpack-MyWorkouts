"""Юнит-тесты скрипта замера UI-тестов ui_test_timing.py.

Фикстура — синтетический JSON в формате `xcresulttool get test-results`:
дерево tests (unit-бандл с параметризованным тестом, UI-бандл из двух тестов),
activity-логи с ожиданиями «Waiting …». Скрипт импортируется по пути (имя
каталога навыка с дефисом не импортируется напрямую), чтение бандла
подменяется — xcresulttool для тестов не нужен; ошибка ввода проверяется
subprocess'ом.
"""

import contextlib
import importlib.util
import io
import subprocess
import sys
import unittest
from pathlib import Path

SCRIPT = Path(__file__).resolve().parent / "ui_test_timing.py"


def load_module():
    spec = importlib.util.spec_from_file_location("ui_test_timing", SCRIPT)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def case(name: str, seconds=None, children=()) -> dict:
    node = {"nodeType": "Test Case", "name": name, "nodeIdentifier": name}
    if seconds is not None:
        node["durationInSeconds"] = seconds
    node["children"] = list(children)
    return node


def argument(name: str, seconds: float) -> dict:
    return {"nodeType": "Arguments", "name": name, "durationInSeconds": seconds}


def activity(title: str, start: float, children=()) -> dict:
    node = {"title": title, "startTime": start}
    if children:
        node["childActivities"] = list(children)
    return node


def make_data() -> dict:
    tests = {
        "testNodes": [
            {
                "nodeType": "Test Plan",
                "name": "Demo",
                "children": [
                    {
                        "nodeType": "Unit test bundle",
                        "name": "DemoTests",
                        "children": [
                            {
                                "nodeType": "Test Suite",
                                "name": "CoreTests",
                                "children": [
                                    case("testFast()", 0.4),
                                    # как в реальном бандле: у параметризованного есть своё время и времена аргументов
                                    case("testParameterized()", 0.3, children=[argument("a", 0.2), argument("b", 0.3)]),
                                    {"nodeType": "Runtime Warning", "name": "Thread running at User-initiated quality-of-service"},
                                ],
                            }
                        ],
                    },
                    {
                        "nodeType": "UI test bundle",
                        "name": "DemoUITests",
                        "children": [
                            {
                                "nodeType": "Test Suite",
                                "name": "SmokeUITests",
                                "children": [case("testFirst()", 30.5), case("testSecond()", 19.5)],
                            }
                        ],
                    },
                ],
            }
        ]
    }
    # Паузы до первого опроса: 1,0 и 0,1 с; у последнего ожидания прогона
    # следующей активности нет — длительность до последнего потомка.
    activities = {
        "testFirst()": {
            "testRuns": [
                {
                    "activities": [
                        activity("Set Up", 100.0),
                        activity('Waiting 5.0s for "Save" Button to exist', 101.0, [activity("Checking existence", 102.0)]),
                        activity('Tap "Save" Button', 102.1),
                        activity('Waiting 2.0s for "Save" Button to not exist', 103.0, [activity("Checking existence", 103.1)]),
                        activity("Tear Down", 103.4),
                    ]
                }
            ]
        },
        "testSecond()": {
            "testRuns": [
                {"activities": [activity('Waiting 10.0s for "Rows" Button to exist', 200.0, [activity("Checking existence", 201.0)])]}
            ]
        },
    }
    summary = {"title": "Test - Demo", "startTime": 100.0, "finishTime": 160.0}
    return {"summary": summary, "tests": tests, "activities": activities}


class TimingTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.module = load_module()

    def run_main(self, *extra_args, data=None) -> tuple[int, str]:
        out = io.StringIO()
        payload = make_data() if data is None else data
        with contextlib.redirect_stdout(out):
            code = self.module.main(["Demo.xcresult", *extra_args], load=lambda path: payload)
        return code, out.getvalue()

    # --- разбор JSON ---

    def test_splits_unit_and_ui_cases(self):
        tests = make_data()["tests"]
        ui_names = [case_node["name"] for case_node in self.module.bundle_cases(tests, self.module.UI_BUNDLE)]
        unit_names = [case_node["name"] for case_node in self.module.bundle_cases(tests, self.module.UNIT_BUNDLE)]
        self.assertEqual(ui_names, ["testFirst()", "testSecond()"])
        self.assertEqual(unit_names, ["testFast()", "testParameterized()"])

    def test_report_sums_unit_and_ui_time(self):
        report = self.module.build_report(**make_data())
        self.assertEqual((report["ui_count"], report["ui_seconds"]), (2, 50.0))
        # Параметризованный тест считается одним, берётся его собственное время:
        # аргументы идут параллельно, сумма их времён — не время теста.
        self.assertEqual((report["unit_count"], report["unit_seconds"]), (2, 0.7))
        self.assertEqual(report["run_seconds"], 60.0)

    def test_case_without_own_time_sums_children(self):
        node = {"nodeType": "Test Case", "name": "x()", "children": [argument("a", 0.2), argument("b", 0.3)]}
        self.assertAlmostEqual(self.module.case_seconds(node), 0.5)

    def test_waits_counted_with_total_and_median_gap(self):
        report = self.module.build_report(**make_data())
        self.assertEqual(report["wait_count"], 3)
        self.assertAlmostEqual(report["wait_seconds"], 2.5)
        self.assertAlmostEqual(report["wait_gap_median"], 1.0)

    def test_top_ui_tests_capped_at_20(self):
        tests = {"testNodes": [{"nodeType": "UI test bundle", "children": [case(f"test{i:02d}()", float(i)) for i in range(25)]}]}
        report = self.module.build_report({}, tests, {})
        self.assertEqual([name for _, name in report["top"]], [f"test{i:02d}()" for i in range(24, 4, -1)])

    def test_wait_without_poll_counted_but_without_gap(self):
        waits = [activity('Waiting 1.0s for "A" Button to exist', 5.0), activity("Tear Down", 6.0)]
        self.assertEqual(self.module.wait_stats(waits), [(1.0, None)])

    # --- коды возврата ---

    def test_exit_1_when_ui_time_over_budget(self):
        code, out = self.run_main("--max-ui-seconds", "49", "--max-wait-gap", "2")
        self.assertEqual(code, 1)
        self.assertIn("UI 50.0 с > 49 с", out)

    def test_exit_1_when_median_gap_over_budget(self):
        code, out = self.run_main("--max-ui-seconds", "100", "--max-wait-gap", "0.5")
        self.assertEqual(code, 1)
        self.assertIn("медианная пауза 1.00 с > 0.5 с", out)

    def test_exit_0_within_budget(self):
        code, out = self.run_main("--max-ui-seconds", "50", "--max-wait-gap", "1")
        self.assertEqual(code, 0)
        self.assertNotIn("бюджет превышен", out)

    def test_default_budgets_are_420_seconds_and_half_a_second(self):
        # Дефолты срабатывают без флагов: пауза 1,0 с > 0,5 с.
        code, out = self.run_main()
        self.assertEqual(code, 1)
        self.assertIn("медианная пауза 1.00 с > 0.5 с", out)
        tests = {"testNodes": [{"nodeType": "UI test bundle", "children": [case("testSlow()", 500.0)]}]}
        code, out = self.run_main(data={"summary": {}, "tests": tests, "activities": {}})
        self.assertEqual(code, 1)
        self.assertIn("UI 500.0 с > 420 с", out)

    def test_missing_bundle_exit_2(self):
        missing = SCRIPT.with_name("missing.xcresult")
        result = subprocess.run([sys.executable, "-I", str(SCRIPT), str(missing)], capture_output=True, text=True)
        self.assertEqual(result.returncode, 2)
        self.assertIn("не найден", result.stderr)


if __name__ == "__main__":
    unittest.main()
