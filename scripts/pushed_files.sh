#!/bin/bash
# Список изменённых файлов в диапазоне push. База: PUSH_FROM/PUSH_TO
# (задаёт pre-push хук из stdin-refs, точный диапазон push); иначе
# upstream (fallback: origin/main, затем main) против HEAD. Логика
# решателя дублируется в scripts/pushed_files_test.py — менять синхронно.
#
# Режимы:
#   (без аргументов)          — печатает изменённые файлы; код 1, если база не найдена
#   --needs-android-gates     — код 0, если среди файлов есть Android-изменения
set -u

if [ "${1:-}" = "--needs-android-gates" ]; then
    repo_dir="."
    mode="--needs-android-gates"
else
    repo_dir="${1:-.}"
    mode="${2:-}"
fi

cd "$repo_dir" || exit 1

if [ -n "${PUSH_FROM:-}" ]; then
    base="$PUSH_FROM"
else
    base=$(git rev-parse --abbrev-ref '@{u}' 2>/dev/null) \
      || base=$(git rev-parse --verify -q origin/main >/dev/null 2>&1 && echo origin/main) \
      || base=$(git rev-parse --verify -q main >/dev/null 2>&1 && echo main) \
      || exit 1
fi
head_rev="${PUSH_TO:-HEAD}"

files=$(git diff --name-only "$(git merge-base "$base" "$head_rev")" "$head_rev")
if [ -z "$files" ]; then
    exit 1
fi

if [ "$mode" = "--needs-android-gates" ]; then
    if printf '%s\n' "$files" | grep -Eq '(\.(kt|kts|toml)$|app/src/main/res/|config/detekt/|\.editorconfig$)'; then
        exit 0
    fi
    exit 1
fi

printf '%s\n' "$files"
