"""Тесты PreToolUse-хука .zcode/hooks/protect_lint_config.py.

Хук читает payload ZCode (tool_name, tool_input, cwd) из stdin и для правок
защищённых путей (список .githooks/protected-paths.txt) печатает решение
«ask»; иначе — пустой вывод. Bash проверяется на пишущее действие + имя
защищённого файла; читающие команды пропускаются.

Запуск: python3 .zcode/hooks/protect_lint_config_test.py
"""

import json
import subprocess
import tempfile
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent.parent
SCRIPT = REPO_ROOT / ".zcode" / "hooks" / "protect_lint_config.py"


class ProtectLintConfigTest(unittest.TestCase):
    def setUp(self) -> None:
        self.repo = Path(tempfile.mkdtemp())
        (self.repo / ".githooks").mkdir()
        (self.repo / ".githooks" / "protected-paths.txt").write_text(
            (REPO_ROOT / ".githooks" / "protected-paths.txt").read_text(encoding="utf-8"),
            encoding="utf-8",
        )

    def run_hook(self, payload: dict) -> str:
        proc = subprocess.run(
            ["python3", str(SCRIPT)],
            input=json.dumps(payload), capture_output=True, text=True, timeout=15,
        )
        self.assertEqual(proc.returncode, 0, proc.stderr)
        return proc.stdout.strip()

    def ask_decision(self, payload: dict) -> dict:
        out = self.run_hook(payload)
        self.assertTrue(out, "ожидали решение «ask», получили пустой вывод")
        decision = json.loads(out)["hookSpecificOutput"]
        self.assertEqual(decision["hookEventName"], "PreToolUse")
        self.assertEqual(decision["permissionDecision"], "ask")
        self.assertTrue(decision["permissionDecisionReason"])
        return decision

    def expect_pass(self, payload: dict) -> None:
        self.assertEqual(self.run_hook(payload), "")

    def edit_payload(self, file_path: str) -> dict:
        return {
            "tool_name": "Edit",
            "tool_input": {"file_path": file_path},
            "cwd": str(self.repo),
        }

    # --- правки защищённых файлов ---

    def test_edit_protected_file_then_ask(self):
        self.ask_decision(self.edit_payload("config/detekt/detekt.yml"))

    def test_edit_protected_file_absolute_path_then_ask(self):
        self.ask_decision(self.edit_payload(str(self.repo / "shared" / "detekt-baseline.xml")))

    def test_edit_protected_file_relative_from_cwd_then_ask(self):
        self.ask_decision(self.edit_payload(".swiftlint.yml"))

    def test_write_protected_hook_dir_then_ask(self):
        self.ask_decision({
            "tool_name": "Write",
            "tool_input": {"file_path": str(self.repo / ".zcode" / "hooks" / "evil.py")},
            "cwd": str(self.repo),
        })

    def test_edit_ordinary_file_then_pass(self):
        self.expect_pass(self.edit_payload("app/src/main/java/com/myworkouts/Foo.kt"))

    def test_edit_guard_test_then_ask(self):
        self.ask_decision(self.edit_payload(
            "app/src/test/java/com/myworkouts/guard/ConventionRules.kt"))

    # --- Bash: пишущее действие + защищённый файл ---

    def test_bash_sed_inplace_on_protected_file_then_ask(self):
        self.ask_decision({
            "tool_name": "Bash",
            "tool_input": {"command": "sed -i '' 's/maxIssues: 0/maxIssues: 5/' config/detekt/detekt.yml"},
            "cwd": str(self.repo),
        })

    def test_bash_rm_protected_baseline_then_ask(self):
        self.ask_decision({
            "tool_name": "Bash",
            "tool_input": {"command": "rm shared/detekt-baseline.xml"},
            "cwd": str(self.repo),
        })

    def test_bash_redirect_into_protected_file_then_ask(self):
        self.ask_decision({
            "tool_name": "Bash",
            "tool_input": {"command": "echo 'x' > .editorconfig"},
            "cwd": str(self.repo),
        })

    def test_bash_git_checkout_protected_file_then_ask(self):
        self.ask_decision({
            "tool_name": "Bash",
            "tool_input": {"command": "git checkout -- .swiftlint.yml"},
            "cwd": str(self.repo),
        })

    # --- Bash: только чтение — пропускается ---

    # «python» сознательно нет в WRITE_ACTIONS хука (read-only прогоны
    # скриптов — не запись, см. комментарий в protect_lint_config.py).
    def test_bash_python_over_protected_script_then_pass(self):
        self.expect_pass({
            "tool_name": "Bash",
            "tool_input": {"command": "python scripts/run_test.py --class Foo"},
            "cwd": str(self.repo),
        })

    def test_bash_cat_protected_file_then_pass(self):
        self.expect_pass({
            "tool_name": "Bash",
            "tool_input": {"command": "cat config/detekt/detekt.yml"},
            "cwd": str(self.repo),
        })

    def test_bash_rg_protected_file_name_then_pass(self):
        self.expect_pass({
            "tool_name": "Bash",
            "tool_input": {"command": "rg maxIssues config/"},
            "cwd": str(self.repo),
        })

    def test_bash_git_diff_protected_file_then_pass(self):
        self.expect_pass({
            "tool_name": "Bash",
            "tool_input": {"command": "git diff -- .swiftlint.yml"},
            "cwd": str(self.repo),
        })

    def test_bash_write_action_without_protected_file_then_pass(self):
        self.expect_pass({
            "tool_name": "Bash",
            "tool_input": {"command": "sed -i '' 's/a/b/' notes.txt"},
            "cwd": str(self.repo),
        })

    # --- прочий ввод ---

    def test_unknown_tool_then_pass(self):
        self.expect_pass({
            "tool_name": "Read",
            "tool_input": {"file_path": "config/detekt/detekt.yml"},
            "cwd": str(self.repo),
        })

    def test_broken_json_then_pass(self):
        proc = subprocess.run(
            ["python3", str(SCRIPT)],
            input="{not json", capture_output=True, text=True, timeout=15,
        )
        self.assertEqual(proc.returncode, 0)
        self.assertEqual(proc.stdout.strip(), "")


if __name__ == "__main__":
    unittest.main()
