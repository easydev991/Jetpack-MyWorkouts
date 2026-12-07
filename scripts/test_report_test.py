"""Тесты scripts/test_report.py: пороги min-tests, свежесть XML, сравнение тест-каунтов.

Запуск: python3 scripts/test_report_test.py
"""

import os
import subprocess
import tempfile
import time
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
SCRIPT = REPO_ROOT / "scripts" / "test_report.py"

PASS_XML = """\
<testsuite name="A" tests="2" failures="0" errors="0" skipped="0">
  <testcase classname="com.a.A" name="first" time="0.1"/>
  <testcase classname="com.a.A" name="second" time="0.2"/>
</testsuite>
"""
FAIL_XML = """\
<testsuite name="B" tests="2" failures="1" errors="0" skipped="0">
  <testcase classname="com.b.B" name="first" time="0.1"/>
  <testcase classname="com.b.B" name="second" time="0.2">
    <failure message="boom">assert failed</failure>
  </testcase>
</testsuite>
"""


def make_results(*xml_bodies: str) -> Path:
    tmp = Path(tempfile.mkdtemp())
    for i, body in enumerate(xml_bodies):
        (tmp / f"TEST-com.example.Class{i}.xml").write_text(body, encoding="utf-8")
    return tmp


def run_script(*args: str) -> subprocess.CompletedProcess:
    return subprocess.run(
        ["python3", "-I", str(SCRIPT), *args],
        capture_output=True, text=True, timeout=30,
    )


class TestReportTest(unittest.TestCase):
    def test_given_passing_results_when_run_then_exit_0_and_report(self):
        proc = run_script(str(make_results(PASS_XML)))
        self.assertEqual(proc.returncode, 0, proc.stderr)
        self.assertIn("СБОРКА УСПЕШНА", proc.stdout)
        self.assertIn("Всего тестов: 2", proc.stdout)

    def test_given_failing_results_when_run_then_exit_1_with_fail_list(self):
        proc = run_script(str(make_results(FAIL_XML)))
        self.assertEqual(proc.returncode, 1)
        self.assertIn("ТЕСТЫ ПРОВАЛИЛИСЬ", proc.stdout)
        self.assertIn("com.b.B::second", proc.stdout)

    # exit 2: тестов меньше порога — пустой/урезанный отчёт не успех
    def test_given_fewer_tests_than_min_tests_when_run_then_exit_2(self):
        proc = run_script(str(make_results(PASS_XML)), "--min-tests", "5")
        self.assertEqual(proc.returncode, 2, proc.stdout)

    def test_given_enough_tests_when_min_tests_then_exit_0(self):
        proc = run_script(str(make_results(PASS_XML)), "--min-tests", "2")
        self.assertEqual(proc.returncode, 0, proc.stdout)

    # exit 3: все XML старше метки — отчёт от предыдущего прогона
    def test_given_stale_xml_when_fresh_since_then_exit_3(self):
        results = make_results(PASS_XML)
        stale = time.time() - 600
        os.utime(results / "TEST-com.example.Class0.xml", (stale, stale))
        proc = run_script(str(results), "--fresh-since", str(int(time.time())))
        self.assertEqual(proc.returncode, 3, proc.stdout)

    def test_given_fresh_xml_when_fresh_since_then_exit_0(self):
        results = make_results(PASS_XML)
        proc = run_script(str(results), "--fresh-since", str(int(time.time()) - 60))
        self.assertEqual(proc.returncode, 0, proc.stdout)

    def test_given_partially_stale_xml_when_fresh_since_then_exit_0(self):
        results = make_results(PASS_XML, PASS_XML)
        stale = time.time() - 600
        os.utime(results / "TEST-com.example.Class0.xml", (stale, stale))
        proc = run_script(str(results), "--fresh-since", str(int(time.time())))
        self.assertEqual(proc.returncode, 0, proc.stdout)

    # exit 4: тест-каунты двух каталогов расходятся
    # (упавшие тесты важнее — код 1 имеет приоритет над 4)
    def test_given_different_counts_when_compare_then_exit_4(self):
        baseline = make_results(PASS_XML)
        current = make_results(PASS_XML, PASS_XML)
        proc = run_script(str(current), "--compare", str(baseline))
        self.assertEqual(proc.returncode, 4, proc.stdout)

    def test_given_same_counts_when_compare_then_exit_0(self):
        baseline = make_results(PASS_XML)
        current = make_results(PASS_XML)
        proc = run_script(str(current), "--compare", str(baseline))
        self.assertEqual(proc.returncode, 0, proc.stdout)


if __name__ == "__main__":
    unittest.main()
