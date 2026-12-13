#!/bin/bash
# Обновление бейджей версий в README.md — без gradle (вызывается из pre-commit
# хука: старт gradle daemon из GUI-клиентов занимает десятки секунд).
# Логика дублирует задачу updateReadmeVersions (gradle/updateReadmeVersions.gradle.kts)
# — менять обе синхронно; тесты — scripts/update_readme_versions_test.py
set -u

repo_dir="${1:-.}"

# head -n 1: берём первое совпадение, как findAfter в gradle-задаче (sed печатает все)
kotlin_version=$(sed -n 's/^kotlin = "\(.*\)"$/\1/p' "$repo_dir/gradle/libs.versions.toml" | head -n 1)
agp_version=$(sed -n 's/^agp = "\(.*\)"$/\1/p' "$repo_dir/gradle/libs.versions.toml" | head -n 1)
gradle_version=$(sed -n 's/.*gradle-\(.*\)-bin.zip.*/\1/p' "$repo_dir/gradle/wrapper/gradle-wrapper.properties" | head -n 1)
# AGP 9: compileSdk задаётся блоком `compileSdk { version = release(N) { minorApiLevel = M } }`
compile_sdk=$(sed -n 's/.*release(\([0-9]*\)).*/\1/p' "$repo_dir/app/build.gradle.kts" | head -n 1)
min_sdk=$(sed -n 's/^[[:space:]]*minSdk = \([0-9]*\)$/\1/p' "$repo_dir/app/build.gradle.kts" | head -n 1)

if [ -z "$kotlin_version" ] || [ -z "$agp_version" ] || [ -z "$gradle_version" ] \
   || [ -z "$compile_sdk" ] || [ -z "$min_sdk" ]; then
    echo "✗ Не удалось извлечь версии из gradle-файлов — бейджи README не обновлены."
    exit 1
fi

if ! grep -q '<!-- BEGIN_VERSIONS -->' "$repo_dir/README.md" \
   || ! grep -q '<!-- END_VERSIONS -->' "$repo_dir/README.md"; then
    echo "✗ Версионные маркеры не найдены в README.md"
    exit 1
fi

new_block="[<img alt=\"Kotlin Version\" src=\"https://img.shields.io/badge/Kotlin_Version-$kotlin_version-purple\">](https://kotlinlang.org/)
[<img alt=\"Android SDK\" src=\"https://img.shields.io/badge/Android_SDK-$compile_sdk-green\">](https://developer.android.com/)
[<img alt=\"Min SDK\" src=\"https://img.shields.io/badge/Min_SDK-$min_sdk-informational\">](https://developer.android.com/)
[<img alt=\"Gradle\" src=\"https://img.shields.io/badge/Gradle-$gradle_version-blue\">](https://gradle.org/)
[<img alt=\"AGP\" src=\"https://img.shields.io/badge/AGP-$agp_version-green\">](https://developer.android.com/tools/releases/gradle-plugin)"

tmp_file=$(mktemp) || exit 1
block_file=$(mktemp) || exit 1
trap 'rm -f "$tmp_file" "$block_file"' EXIT
printf '%s\n' "$new_block" > "$block_file"
if awk -v blockfile="$block_file" '
    /^<!-- BEGIN_VERSIONS -->$/ { print; inblock=1
        while ((getline line < blockfile) > 0) print line
        next }
    inblock && /^<!-- END_VERSIONS -->$/ { inblock=0 }
    !inblock { print }
' "$repo_dir/README.md" > "$tmp_file"; then
    mv "$tmp_file" "$repo_dir/README.md"
    echo "✓ Versions updated successfully"
else
    echo "✗ Failed to update versions"
    exit 1
fi
