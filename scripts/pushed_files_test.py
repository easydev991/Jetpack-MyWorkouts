"""Интеграционный тест scripts/pushed_files.sh.

Скрипт вызывается pre-push хуком: печатает изменённые файлы между
upstream и HEAD (fallback: origin/main, затем main); без базы — пустой
вывод и код 1. Режим --needs-android-gates решает, запускать ли
Android-гейты (kt/kts/toml, app/src/main/res/, config/detekt/,
.editorconfig).

Запуск: python3 scripts/pushed_files_test.py
"""

import os
import subprocess
import tempfile
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
SCRIPT = REPO_ROOT / "scripts" / "pushed_files.sh"


class PushedFilesTest(unittest.TestCase):
    def init_repo(self) -> Path:
        tmp = Path(tempfile.mkdtemp())
        git = {"cwd": tmp, "capture_output": True, "text": True, "check": True}
        subprocess.run(["git", "init", "-b", "main"], **git)
        subprocess.run(["git", "config", "user.email", "t@t"], **git)
        subprocess.run(["git", "config", "user.name", "t"], **git)
        return tmp

    def git(self, repo: Path, *args: str) -> subprocess.CompletedProcess:
        return subprocess.run(["git", *args], cwd=repo, capture_output=True, text=True)

    def run_script(self, repo: Path, *args: str, env: dict | None = None) -> subprocess.CompletedProcess:
        return subprocess.run(
            ["bash", str(SCRIPT), *args],
            cwd=repo, capture_output=True, text=True, timeout=30,
            env={**os.environ, **env} if env else None,
        )

    def commit(self, repo: Path, *files: str) -> None:
        git = {"cwd": repo, "capture_output": True, "text": True, "check": True}
        for f in files:
            path = repo / f
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text("content\n", encoding="utf-8")
            subprocess.run(["git", "add", f], **git)
        subprocess.run(["git", "commit", "-m", "c"], **git)

    # --- список изменённых файлов ---

    def test_given_upstream_when_run_then_lists_files_since_upstream(self):
        repo = self.init_repo()
        self.commit(repo, "README.md")
        self.git(repo, "checkout", "-b", "feature")
        self.commit(repo, "app/src/main/java/App.kt", "docs/note.md")
        self.git(repo, "update-ref", "refs/remotes/origin/main",
                 self.git(repo, "rev-parse", "main").stdout.strip())
        proc = self.run_script(repo)
        self.assertEqual(proc.returncode, 0, proc.stderr)
        self.assertEqual(proc.stdout.split(), ["app/src/main/java/App.kt", "docs/note.md"])

    def test_given_no_upstream_when_run_then_falls_back_to_main(self):
        repo = self.init_repo()
        self.commit(repo, "README.md")
        self.git(repo, "checkout", "-b", "feature")
        self.commit(repo, "app/build.gradle.kts")
        proc = self.run_script(repo)
        self.assertEqual(proc.returncode, 0, proc.stderr)
        self.assertEqual(proc.stdout.split(), ["app/build.gradle.kts"])

    def test_given_no_base_when_run_then_empty_output_and_exit_1(self):
        repo = self.init_repo()
        self.commit(repo, "README.md")
        proc = self.run_script(repo)
        self.assertEqual(proc.returncode, 1)
        self.assertEqual(proc.stdout, "")

    # --- явный диапазон push (PUSH_FROM/PUSH_TO из stdin pre-push) ---

    def test_given_push_range_when_run_then_lists_files_in_range(self):
        repo = self.init_repo()
        self.commit(repo, "README.md")
        self.git(repo, "checkout", "-b", "feature")
        self.commit(repo, "app/src/main/java/App.kt")
        prev_main = self.git(repo, "rev-parse", "main").stdout.strip()
        self.commit(repo, "docs/note.md")
        head = self.git(repo, "rev-parse", "HEAD").stdout.strip()
        proc = self.run_script(repo, env={"PUSH_FROM": prev_main, "PUSH_TO": head})
        self.assertEqual(proc.returncode, 0, proc.stderr)
        self.assertEqual(proc.stdout.split(), ["app/src/main/java/App.kt", "docs/note.md"])

    # --- режим --needs-android-gates ---

    def needs_gates(self, repo: Path, *files: str) -> bool:
        self.git(repo, "checkout", "-b", "feature")
        self.commit(repo, *files)
        proc = self.run_script(repo, "--needs-android-gates")
        self.assertIn(proc.returncode, (0, 1), proc.stderr)
        return proc.returncode == 0

    def test_android_gates_needed_for_kotlin(self):
        repo = self.init_repo()
        self.commit(repo, "README.md")
        self.assertTrue(self.needs_gates(repo, "Some.kt"))

    def test_android_gates_needed_for_toml(self):
        repo = self.init_repo()
        self.commit(repo, "README.md")
        self.assertTrue(self.needs_gates(repo, "gradle/libs.versions.toml"))

    def test_android_gates_needed_for_res_and_detekt_and_editorconfig(self):
        repo = self.init_repo()
        self.commit(repo, "README.md")
        self.assertTrue(self.needs_gates(repo, "app/src/main/res/values/strings.xml"))
        repo = self.init_repo()
        self.commit(repo, "README.md")
        self.assertTrue(self.needs_gates(repo, "config/detekt/detekt.yml"))
        repo = self.init_repo()
        self.commit(repo, "README.md")
        self.assertTrue(self.needs_gates(repo, ".editorconfig"))

    def test_android_gates_not_needed_for_docs_only(self):
        repo = self.init_repo()
        self.commit(repo, "README.md")
        self.assertFalse(self.needs_gates(repo, "docs/notes.md", "SwiftUI/Swift.swift"))


if __name__ == "__main__":
    unittest.main()
