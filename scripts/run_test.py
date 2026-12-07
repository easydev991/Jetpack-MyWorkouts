#!/usr/bin/env python3
"""Точечный прогон одного тестового класса/метода одной командой.

Использование:
  python3 scripts/run_test.py --class com.myworkouts.domain.DomainPurityTest \
      [--method test_name] [--flavor github|rustore]

Source set определяется по расположению файла класса (app/src/test,
app/src/androidTest, shared/src/commonTest). Прогон идёт с --rerun-tasks
(Test-задача при неизменённых входах уходит в UP-TO-DATE и не переписывает
XML — сверка свежести дала бы ложную «устаревшую» ошибку), затем вызывается
test_report.py с --min-tests 1 --fresh-since <старт прогона>.
"""

import argparse
import shlex
import subprocess
import sys
import time
from dataclasses import dataclass
from pathlib import Path

GREEN = "\033[1;32m"
RED = "\033[1;31m"
RESET = "\033[0m"

REPO_ROOT = Path(__file__).resolve().parent.parent

# (корень исходников, путь к исходнику, задача gradle, каталог XML-результатов)
# Каталог результатов — именно каталог задачи (Gradle при rerun чистит его):
# агрегатный app/build/test-results подхватил бы XML прошлых прогонов.
SOURCE_SETS = [
    ("app/src/test", "app/build/test-results/test{FLAVOR}DebugUnitTest",
     "test{FLAVOR}DebugUnitTest"),
    ("app/src/androidTest", "app/build/outputs/androidTest-results/connected/debug",
     ":app:connected{FLAVOR}DebugAndroidTest"),
    ("shared/src/commonTest", "shared/build/test-results/testAndroidHostTest",
     ":shared:testAndroidHostTest"),
]


@dataclass
class SourceSet:
    results_dir: str
    gradle_task: str
    is_android_test: bool


def resolve_source_set(fqn: str, repo_root: Path = REPO_ROOT) -> SourceSet:
    """Ищет файл класса <fqn>.kt по исходникам и возвращает настройки прогона."""
    rel = fqn.replace(".", "/")
    for src_root, results_dir, task in SOURCE_SETS:
        base = repo_root / src_root
        for sub in ("java", "kotlin"):
            if (base / sub / f"{rel}.kt").exists():
                return SourceSet(
                    results_dir=results_dir.format(FLAVOR="__FLAVOR__"),
                    gradle_task=task.format(FLAVOR="__FLAVOR__"),
                    is_android_test="androidTest" in src_root,
                )
    print(
        f"{RED}Класс {fqn} не найден ни в app/src/test, app/src/androidTest "
        f"ни в shared/src/commonTest{RESET}\n"
        "Подсказка: укажите FQN класса теста, например "
        "com.myworkouts.domain.DomainPurityTest"
    )
    sys.exit(1)


def build_command(sourceset: SourceSet, fqn: str, method: str | None,
                  flavor: str) -> list[str]:
    """Собирает полную gradle-команду прогона с --rerun-tasks."""
    task = sourceset.gradle_task.replace("__FLAVOR__", {"github": "Github",
                                                        "rustore": "Rustore"}[flavor])
    runner_class = f"{fqn}#{method}" if method else fqn
    filter_value = runner_class if sourceset.is_android_test else \
        f"{fqn}.{method}" if method else fqn
    if sourceset.is_android_test:
        task += f" -Pandroid.testInstrumentationRunnerArguments.class={filter_value}"
    else:
        task += f' --tests "{filter_value}"'
    return shlex.split(f"./gradlew {task} --rerun-tasks --console=plain")


def main():
    parser = argparse.ArgumentParser(
        description="Точечный прогон одного тестового класса/метода"
    )
    parser.add_argument("--class", dest="class_fqn", required=True,
                        help="FQN тестового класса, например com.myworkouts.domain.DomainPurityTest")
    parser.add_argument("--method", help="имя метода (необязательно)")
    parser.add_argument("--flavor", choices=["github", "rustore"], default="github")
    parser.add_argument("--repo-root", type=Path, default=REPO_ROOT,
                        help=argparse.SUPPRESS)
    parser.add_argument("--dry-run", action="store_true",
                        help="напечатать команду и не запускать")
    args = parser.parse_args()

    sourceset = resolve_source_set(args.class_fqn, args.repo_root)
    title = {"github": "Github", "rustore": "Rustore"}[args.flavor]
    sourceset.results_dir = sourceset.results_dir.replace("__FLAVOR__", title)
    cmd = build_command(sourceset, args.class_fqn, args.method, args.flavor)

    if args.dry_run:
        print(shlex.join(cmd))
        print(f"Отчёт: test_report.py {sourceset.results_dir} "
              "--min-tests 1 --fresh-since <старт>")
        return

    started = time.time()
    build_status = subprocess.run(cmd, cwd=args.repo_root).returncode

    report_cmd = [
        "python3", str(args.repo_root / "scripts" / "test_report.py"),
        str(args.repo_root / sourceset.results_dir),
        "--min-tests", "1", "--fresh-since", str(started),
    ]
    report_status = subprocess.run(report_cmd).returncode

    if build_status != 0:
        print(f"{RED}[FAIL] СБОРКА ПРОВАЛИЛАСЬ (exit={build_status}) — "
              "отчёт может быть от предыдущего прогона" + RESET)
        sys.exit(build_status)
    sys.exit(report_status)


if __name__ == "__main__":
    main()
