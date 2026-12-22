#!/bin/bash
# Stop-хук ZCode: быстрая проверка стандартов Swift-кода при остановке сессии
# (check-swift-standards, без сборки — var-let в Stop не входит). Третий слой
# контура: pre-commit → pre-push → Stop → opencode-плагин. Без my-tools —
# exit 0 с предупреждением: каждая остановка сессии не должна падать
# (публичные клоны без инструментов владельца).
repo_dir="${ZCODE_PROJECT_DIR:-$(cd "$(dirname "$0")/../.." && pwd)}"

if ! command -v check-swift-standards-for-petprojects >/dev/null 2>&1; then
    echo "⚠ my-tools не установлен — Stop-гейт стандартов Swift пропущен."
    exit 0
fi

cd "$repo_dir" || exit 0
check-swift-standards-for-petprojects --repo SwiftUI-MyWorkouts
