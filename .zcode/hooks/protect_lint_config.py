"""PreToolUse-хук ZCode: защита настроек линтеров и guard-контура.

Читает payload ZCode (tool_name, tool_input, cwd) — JSON из stdin, одна
строка. Для правки (Edit/Write) защищённого пути из
.githooks/protected-paths.txt, а также Bash-команды с пишущим действием и
именем защищённого файла — печатает решение «ask» (запрос подтверждения
владельца). Иначе — пустой вывод.

Гипотеза «в субагентах хуки не выполняются» не подтверждена эмпирически;
второй слой защиты — pre-push (.githooks/pre-push) по тому же списку.
"""

import json
import re
import sys
from pathlib import Path

# Пишущие действия в Bash: команда попадает под хук только при наличии
# одного из этих маркеров И имени защищённого файла. «python» здесь нет:
# маркер матчится и на read-only прогон скриптов (run_test.py) — шум ask
# на каждом тесте; запись из python ловят Edit/Write-ветка и pre-push.
WRITE_ACTIONS = (
    "sed -i", "perl -i", "tee", "mv ", "cp ", "rm ",
    "git checkout", "git restore", "git apply",
)

# Запись через redirect: голая подстрока «>» давала ложный «ask» на
# составных read-only командах с «2>&1»/«2>/dev/null» (перенаправление
# stderr/stdout, не запись в файл) — эти два шумовых паттерна вырезаются
# из команды перед поиском «>». Остальные redirect'ы — включая «2> файл»
# (запись stderr В защищённый файл) — защищаются как запись.
STDERR_REDIRECT_RE = re.compile(r"\d>&\d|\d>/dev/null")


def has_write_action(command: str) -> bool:
    """Подстрочные маркеры плюс redirect-запись (после вычета шума stderr)."""
    if any(action in command for action in WRITE_ACTIONS):
        return True
    return ">" in STDERR_REDIRECT_RE.sub("", command)


def repo_root(cwd: str) -> Path | None:
    """Корень репо: подъём от cwd до каталога с .githooks/protected-paths.txt."""
    current = Path(cwd).resolve()
    while current != current.parent:
        if (current / ".githooks" / "protected-paths.txt").is_file():
            return current
        current = current.parent
    return None


def protected_patterns(root: Path) -> list[str]:
    text = (root / ".githooks" / "protected-paths.txt").read_text(encoding="utf-8")
    return [
        line.strip() for line in text.splitlines()
        if line.strip() and not line.strip().startswith("#")
    ]


def protected_hit(rel_path: str, patterns: list[str]) -> str | None:
    for pattern in patterns:
        if re.fullmatch(pattern, rel_path):
            return pattern
        if pattern.endswith("/") and rel_path.startswith(pattern.replace("\\", "")):
            return pattern
    return None


def protected_tokens(pattern: str) -> list[str]:
    """Строки для поиска в Bash-команде: путь и имя файла без regex-экранирования."""
    plain = pattern.replace("\\", "")
    tokens = [plain]
    name = plain.rstrip("/").rsplit("/", 1)[-1]
    if name and name != plain:
        tokens.append(name)
    return tokens


def ask(reason: str) -> None:
    print(json.dumps({
        "hookSpecificOutput": {
            "hookEventName": "PreToolUse",
            "permissionDecision": "ask",
            "permissionDecisionReason": reason,
        }
    }))


def main() -> None:
    try:
        payload = json.loads(sys.stdin.readline())
    except (ValueError, json.JSONDecodeError):
        return
    tool_name = payload.get("tool_name", "")
    tool_input = payload.get("tool_input") or {}
    cwd = payload.get("cwd") or "."
    root = repo_root(cwd)
    if root is None:
        return
    patterns = protected_patterns(root)

    reason = (
        "Защищённый путь контура проверок: ослабление линтеров/baseline/"
        "guard-тестов — только с явного указания владельца репо "
        "(список: .githooks/protected-paths.txt)."
    )

    if tool_name in ("Edit", "Write"):
        file_path = str(tool_input.get("file_path", "") or "")
        if not file_path:
            return
        path = Path(file_path)
        if not path.is_absolute():
            path = Path(cwd) / path
        path = path.resolve()
        try:
            rel = str(path.relative_to(root))
        except ValueError:
            return
        hit = protected_hit(rel, patterns)
        if hit:
            ask(f"{reason} Путь: {hit}")
        return

    if tool_name == "Bash":
        command = str(tool_input.get("command", "") or "")
        if not has_write_action(command):
            return
        for pattern in patterns:
            if any(token in command for token in protected_tokens(pattern)):
                ask(f"{reason} Совпадение: {pattern}")
                return


if __name__ == "__main__":
    main()
