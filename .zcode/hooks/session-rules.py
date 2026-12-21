#!/usr/bin/env python3
"""SessionStart-хук: инжект проектных правил в контекст сессии ZCode.

stdout обязан быть строгим JSON вида
{"hookSpecificOutput": {"hookEventName": "SessionStart", "additionalContext": ...}}
— иначе вывод отбрасывается валидатором хук-раннера.
"""
import json
import os
import sys

project = os.environ.get("ZCODE_PROJECT_DIR") or os.getcwd()
sources = [
    os.path.join(project, ".agents", "rules", "test-execution.md"),
    os.path.join(project, ".agents", "rules", "android-emulator.md"),
]
parts = []
for path in sources:
    try:
        with open(path, encoding="utf-8") as f:
            parts.append(f.read().strip())
    except OSError:
        pass  # файла нет — пропускаем, сессию не роняем
if parts:
    context = "Проектные правила репозитория (автоинжект):\n\n" + "\n\n---\n\n".join(
        parts
    )
else:
    context = (
        "Внимание: session-rules.py не нашёл ни одного файла правил "
        "(ожидались .agents/rules/test-execution.md и "
        ".agents/rules/android-emulator.md) — проверь пути."
    )
json.dump(
    {
        "hookSpecificOutput": {
            "hookEventName": "SessionStart",
            "additionalContext": context,
        }
    },
    sys.stdout,
    ensure_ascii=False,
)
