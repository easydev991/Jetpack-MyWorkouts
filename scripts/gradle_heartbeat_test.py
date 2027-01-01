"""Интеграционный тест scripts/gradle_heartbeat.sh.

Обёртка gradle-прогонов: печатает heartbeat каждые INTERVAL секунд
молчания, хвост лога (3 строки при успехе, 80 при падении) и пробрасывает
exit-статус команды. Интервал переопределяется env-переменной
GRADLE_HEARTBEAT_INTERVAL — тесты гоняются с секундным интервалом
вместо продовых 30 с. Время заглушено: sleep в PATH подменён, 1 «секунда»
длится 50 мс, формат вывода скрипта не зависит от реального времени.

Запуск: python3 scripts/gradle_heartbeat_test.py
"""

import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
SCRIPT = REPO_ROOT / "scripts" / "gradle_heartbeat.sh"


def run_heartbeat(command: list[str], interval: int = 1) -> subprocess.CompletedProcess:
    """INTERVAL в «секундах» скрипта. Время заглушено: sleep с аргументом
    интервала длится 50 мс вместо 1 с (остальные sleep — реальные), поэтому
    тест с молчаливой командой идёт ~0.5 с, а не 3 с; формат вывода
    `[heartbeat +Ns]` остаётся продовым."""
    stub_dir = tempfile.mkdtemp()
    stub = Path(stub_dir) / "sleep"
    stub.write_text(
        "#!/bin/sh\n"
        f'[ "$1" = "{interval}" ] && exec /bin/sleep 0.05\n'
        'exec /bin/sleep "$@"\n'
    )
    stub.chmod(0o755)
    try:
        return subprocess.run(
            [str(SCRIPT), *command],
            capture_output=True,
            text=True,
            env={
                **os.environ,
                "GRADLE_HEARTBEAT_INTERVAL": str(interval),
                "PATH": stub_dir + os.pathsep + os.environ.get("PATH", ""),
            },
        )
    finally:
        shutil.rmtree(stub_dir, ignore_errors=True)


class GradleHeartbeatTest(unittest.TestCase):
    def test_success_passes_through_status_and_tail_three_lines(self):
        # Given / When — команда печатает 5 строк и завершается с 0
        result = run_heartbeat(
            ["zsh", "-c", "echo line1; echo line2; echo line3; echo line4; echo line5"]
        )

        # Then — exit 0, в выводе только хвост 3 строки
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("line3", result.stdout)
        self.assertIn("line5", result.stdout)
        self.assertNotIn("line1", result.stdout)

    def test_heartbeat_printed_while_command_silent(self):
        # Given / When — молчаливая команда живёт дольше интервала (1 с)
        # Команда молчит 0.3 с реального времени — с запасом переживает два
        # интервала (2 × 50 мс), heartbeat успевает напечататься дважды.
        result = run_heartbeat(["sleep", "0.3"], interval=1)

        # Then — exit 0, heartbeats напечатались за время молчания
        # (проверяем только префикс `[heartbeat +Ns]`: суффикс-сводка —
        # текущая gradle-задача, формат `[heartbeat +%ss] %s` может меняться)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("[heartbeat +1s]", result.stdout)
        self.assertIn("[heartbeat +2s]", result.stdout)

    def test_failure_status_and_tail_passed_through(self):
        # Given / When — команда падает с кодом 5
        result = run_heartbeat(["zsh", "-c", "echo boom-detail; exit 5"])

        # Then — статус 5 проброшен, хвост лога напечатан
        self.assertEqual(result.returncode, 5, result.stdout + result.stderr)
        self.assertIn("boom-detail", result.stdout)


if __name__ == "__main__":
    unittest.main()
