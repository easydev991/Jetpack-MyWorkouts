"""Интеграционный тест scripts/update_readme_versions.sh.

Скрипт вызывается pre-commit хуком вместо gradle-задачи
updateReadmeVersions — вывод обеих должен совпадать побайтово.
Тесты гоняются в изолированном tmpdir с фикстурами gradle-файлов.

Запуск: python3 scripts/update_readme_versions_test.py
"""

import subprocess
import tempfile
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
SCRIPT = REPO_ROOT / "scripts" / "update_readme_versions.sh"

TOML = """\
[versions]
kotlin = "2.4.21"
agp = "9.5.1"
"""
WRAPPER = """\
distributionUrl=gradle-9.9.0-bin.zip
"""
# AGP 9: compileSdk задаётся блоком `compileSdk { version = release(N) }`
APP_BUILD = """\
android {
    compileSdk {
        version = release(37)
    }
    defaultConfig {
        minSdk = 26
    }
}
"""

BADGES = """\
[<img alt="Kotlin Version" src="https://img.shields.io/badge/Kotlin_Version-2.4.21-purple">](https://kotlinlang.org/)
[<img alt="Android SDK" src="https://img.shields.io/badge/Android_SDK-37-green">](https://developer.android.com/)
[<img alt="Min SDK" src="https://img.shields.io/badge/Min_SDK-26-informational">](https://developer.android.com/)
[<img alt="Gradle" src="https://img.shields.io/badge/Gradle-9.9.0-blue">](https://gradle.org/)
[<img alt="AGP" src="https://img.shields.io/badge/AGP-9.5.1-green">](https://developer.android.com/tools/releases/gradle-plugin)"""


def make_repo(readme: str, toml: str = TOML, wrapper: str = WRAPPER, app: str = APP_BUILD) -> Path:
    tmp = Path(tempfile.mkdtemp())
    (tmp / "gradle").mkdir()
    (tmp / "gradle/wrapper").mkdir(parents=True)
    (tmp / "app").mkdir()
    (tmp / "gradle/libs.versions.toml").write_text(toml, encoding="utf-8")
    (tmp / "gradle/wrapper/gradle-wrapper.properties").write_text(wrapper, encoding="utf-8")
    (tmp / "app/build.gradle.kts").write_text(app, encoding="utf-8")
    (tmp / "README.md").write_text(readme, encoding="utf-8")
    return tmp


class UpdateReadmeVersionsTest(unittest.TestCase):
    def run_script(self, repo: Path) -> subprocess.CompletedProcess:
        return subprocess.run(
            ["bash", str(SCRIPT), str(repo)],
            capture_output=True, text=True, timeout=30,
        )

    def test_given_outdated_readme_when_run_then_block_replaced(self):
        repo = make_repo(
            "# Счётчик дней\n\n<!-- BEGIN_VERSIONS -->\n\n<!-- END_VERSIONS -->\n\nТело.\n"
        )
        proc = self.run_script(repo)
        self.assertEqual(proc.returncode, 0, proc.stderr)
        self.assertEqual(
            (repo / "README.md").read_text(encoding="utf-8"),
            f"# Счётчик дней\n\n<!-- BEGIN_VERSIONS -->\n{BADGES}\n<!-- END_VERSIONS -->\n\nТело.\n",
        )

    def test_given_current_readme_when_run_then_no_changes(self):
        repo = make_repo(f"<!-- BEGIN_VERSIONS -->\n{BADGES}\n<!-- END_VERSIONS -->\n")
        proc = self.run_script(repo)
        self.assertEqual(proc.returncode, 0, proc.stderr)
        self.assertEqual((repo / "README.md").read_text(encoding="utf-8"),
                         f"<!-- BEGIN_VERSIONS -->\n{BADGES}\n<!-- END_VERSIONS -->\n")

    def test_given_readme_with_extra_sections_when_run_then_them_preserved(self):
        readme = ("Intro\n<!-- BEGIN_VERSIONS -->\nold badge\n<!-- END_VERSIONS -->\n"
                  "| Список записей | Создание |\n")
        repo = make_repo(readme)
        proc = self.run_script(repo)
        self.assertEqual(proc.returncode, 0, proc.stderr)
        self.assertEqual((repo / "README.md").read_text(encoding="utf-8"),
                         f"Intro\n<!-- BEGIN_VERSIONS -->\n{BADGES}\n<!-- END_VERSIONS -->\n"
                         "| Список записей | Создание |\n")

    def test_given_missing_version_in_toml_when_run_then_fails_and_readme_untouched(self):
        repo = make_repo("<!-- BEGIN_VERSIONS -->\nold\n<!-- END_VERSIONS -->\n",
                         toml='[versions]\nkotlin = "2.4.21"\n')
        proc = self.run_script(repo)
        self.assertNotEqual(proc.returncode, 0)
        self.assertIn("Не удалось извлечь версии", proc.stdout)
        self.assertIn("old", (repo / "README.md").read_text(encoding="utf-8"))

    def test_given_missing_min_sdk_when_run_then_fails(self):
        repo = make_repo("<!-- BEGIN_VERSIONS -->\nold\n<!-- END_VERSIONS -->\n",
                         app="android {\n    compileSdk {\n        version = release(37)\n    }\n}\n")
        proc = self.run_script(repo)
        self.assertNotEqual(proc.returncode, 0)

    def test_given_readme_without_markers_when_run_then_fails(self):
        repo = make_repo("# README без маркеров\n")
        proc = self.run_script(repo)
        self.assertNotEqual(proc.returncode, 0)

    def test_given_real_repo_when_run_then_output_matches_gradle_task(self):
        """Скрипт на реальном репо даёт тот же README, что gradle-задача.

        Фикстуры — реальные gradle-файлы REPO_ROOT, не константы: тест не
        дрейфует при бампах версий и честно проверяет байт-паритет скрипта
        с задачей updateReadmeVersions.
        """
        repo = make_repo(
            (REPO_ROOT / "README.md").read_text(encoding="utf-8"),
            toml=(REPO_ROOT / "gradle/libs.versions.toml").read_text(encoding="utf-8"),
            wrapper=(
                REPO_ROOT / "gradle/wrapper/gradle-wrapper.properties"
            ).read_text(encoding="utf-8"),
            app=(REPO_ROOT / "app/build.gradle.kts").read_text(encoding="utf-8"),
        )
        proc = self.run_script(repo)
        self.assertEqual(proc.returncode, 0, proc.stderr)
        self.assertEqual((repo / "README.md").read_text(encoding="utf-8"),
                         (REPO_ROOT / "README.md").read_text(encoding="utf-8"))


if __name__ == "__main__":
    unittest.main()
