"""Тесты scripts/run_test.py: определение source set по FQN и сборка gradle-команды.

Запуск: python3 scripts/run_test_test.py
"""

import subprocess
import tempfile
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
SCRIPT = REPO_ROOT / "scripts" / "run_test.py"


def make_repo(*paths: str) -> Path:
    tmp = Path(tempfile.mkdtemp())
    for rel in paths:
        f = tmp / rel
        f.parent.mkdir(parents=True, exist_ok=True)
        f.write_text("class Stub\n", encoding="utf-8")
    return tmp


class ResolveSourceSetTest(unittest.TestCase):
    def test_given_app_test_file_when_resolve_then_jvm(self):
        repo = make_repo("app/src/test/java/com/myworkouts/domain/FooTest.kt")
        proc = self.run_lookup(repo, "com.myworkouts.domain.FooTest")
        self.assertIn("app/build/test-results", proc.stdout)

    def test_given_android_test_file_when_resolve_then_android_test(self):
        repo = make_repo("app/src/androidTest/java/com/myworkouts/ui/BarTest.kt")
        proc = self.run_lookup(repo, "com.myworkouts.ui.BarTest")
        self.assertIn("androidTest-results", proc.stdout)

    def test_given_common_test_file_when_resolve_then_shared(self):
        repo = make_repo("shared/src/commonTest/kotlin/com/myworkouts/domain/BazTest.kt")
        proc = self.run_lookup(repo, "com.myworkouts.domain.BazTest")
        self.assertIn("shared/build/test-results", proc.stdout)

    def test_given_unknown_class_when_resolve_then_error_with_hint(self):
        repo = make_repo("app/src/test/java/com/myworkouts/domain/FooTest.kt")
        proc = self.run_lookup(repo, "com.myworkouts.domain.Missing")
        self.assertNotEqual(proc.returncode, 0)
        self.assertIn("com.myworkouts.domain.Missing", proc.stdout + proc.stderr)
        self.assertTrue(proc.stdout + proc.stderr)  # подсказка непустая

    def run_lookup(self, repo: Path, fqn: str) -> subprocess.CompletedProcess:
        return subprocess.run(
            ["python3", "-I", str(SCRIPT), "--class", fqn,
             "--repo-root", str(repo), "--dry-run"],
            capture_output=True, text=True, timeout=30,
        )


class BuildCommandTest(unittest.TestCase):
    """Сборка команды проверяется по выводу --dry-run (команда не запускается)."""

    def test_jvm_command_uses_flavor_task_and_rerun(self):
        repo = make_repo("app/src/test/java/com/myworkouts/domain/FooTest.kt")
        proc = self.run_dry(repo, "com.myworkouts.domain.FooTest",
                            method="first_case", flavor="rustore")
        self.assertEqual(proc.returncode, 0, proc.stderr)
        cmd = proc.stdout
        self.assertIn("testRustoreDebugUnitTest", cmd)
        self.assertIn("--tests", cmd)
        self.assertIn("com.myworkouts.domain.FooTest.first_case", cmd)
        self.assertIn("--rerun-tasks", cmd)
        self.assertIn("--min-tests", cmd)
        self.assertIn("--fresh-since", cmd)
        self.assertNotIn("connected", cmd)

    def test_android_test_command_uses_runner_arguments(self):
        repo = make_repo("app/src/androidTest/java/com/myworkouts/ui/BarTest.kt")
        proc = self.run_dry(repo, "com.myworkouts.ui.BarTest", method="shows_list")
        self.assertEqual(proc.returncode, 0, proc.stderr)
        cmd = proc.stdout
        self.assertIn("connectedGithubDebugAndroidTest", cmd)
        self.assertIn("android.testInstrumentationRunnerArguments.class=", cmd)
        self.assertIn("com.myworkouts.ui.BarTest#shows_list", cmd)
        self.assertIn("--rerun-tasks", cmd)

    def test_android_test_without_method_filters_whole_class(self):
        repo = make_repo("app/src/androidTest/java/com/myworkouts/ui/BarTest.kt")
        proc = self.run_dry(repo, "com.myworkouts.ui.BarTest")
        self.assertEqual(proc.returncode, 0, proc.stderr)
        cmd = proc.stdout
        self.assertIn("class=com.myworkouts.ui.BarTest ", cmd)  # класс целиком
        self.assertNotIn("#None", cmd)

    def test_shared_command_uses_host_test_task(self):
        repo = make_repo("shared/src/commonTest/kotlin/com/myworkouts/domain/BazTest.kt")
        proc = self.run_dry(repo, "com.myworkouts.domain.BazTest", method="parses")
        self.assertEqual(proc.returncode, 0, proc.stderr)
        cmd = proc.stdout
        self.assertIn(":shared:testAndroidHostTest", cmd)
        self.assertIn("com.myworkouts.domain.BazTest.parses", cmd)
        self.assertIn("--rerun-tasks", cmd)

    def test_help_is_available(self):
        proc = subprocess.run(
            ["python3", "-I", str(SCRIPT), "--help"],
            capture_output=True, text=True, timeout=30,
        )
        self.assertEqual(proc.returncode, 0, proc.stderr)
        self.assertIn("--class", proc.stdout)

    def run_dry(self, repo: Path, fqn: str, method: str | None = None,
                flavor: str = "github") -> subprocess.CompletedProcess:
        args = ["python3", "-I", str(SCRIPT), "--class", fqn,
                "--repo-root", str(repo), "--dry-run", "--flavor", flavor]
        if method:
            args += ["--method", method]
        return subprocess.run(args, capture_output=True, text=True, timeout=30)


if __name__ == "__main__":
    unittest.main()
