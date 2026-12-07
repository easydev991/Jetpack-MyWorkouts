"""Юнит-тесты гейта дрейфа локализации check_xcstrings_drift.py.

Фикстура — изолированный фейк-репозиторий во временном каталоге: маркерная
папка SwiftUI-MyWorkouts/SwiftUI-MyWorkouts, каталог строк, swift-файлы.
Скрипт импортируется по пути (имя каталога навыка с дефисом не импортируется
напрямую), боевой контракт (отчёты + коды возврата) проверяется subprocess'ом.
"""

import importlib.util
import json
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).resolve().parent / "check_xcstrings_drift.py"
CATALOG_REL = "SwiftUI-MyWorkouts/SwiftUI-MyWorkouts/SupportingFiles/Localizable.xcstrings"

MISSING = "в коде, но нет в каталоге"
NO_LOC = "в коде, но нет перевода ru+en"
BAD_PLURAL = "plural без полного набора форм"
NOT_SNAKE = "ключи не в snake_case"
UNUSED = "ключи без ссылок"


def load_module():
    spec = importlib.util.spec_from_file_location("check_xcstrings_drift", SCRIPT)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def string_unit(value: str) -> dict:
    return {"stringUnit": {"state": "translated", "value": value}}


def plural_unit(forms: dict) -> dict:
    return {"variations": {"plural": {form: string_unit(v) for form, v in forms.items()}}}


class GateTest(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp())

    def make_repo(self, swift_texts, catalog) -> Path:
        root = Path(tempfile.mkdtemp(dir=self.tmp))
        (root / "SwiftUI-MyWorkouts/SwiftUI-MyWorkouts/SupportingFiles").mkdir(parents=True)
        (root / CATALOG_REL).write_text(
            json.dumps({"sourceLanguage": "ru", "strings": catalog}, ensure_ascii=False), encoding="utf-8"
        )
        screens = root / "SwiftUI-MyWorkouts/SwiftUI-MyWorkouts/Screens"
        screens.mkdir(parents=True)
        for i, text in enumerate(swift_texts):
            (screens / f"Screen{i}.swift").write_text(text, encoding="utf-8")
        return root

    def run_gate(self, root, *extra_args) -> subprocess.CompletedProcess:
        return subprocess.run(
            [sys.executable, "-I", str(SCRIPT), "--root", str(root), *extra_args],
            capture_output=True,
            text=True,
        )

    @staticmethod
    def reports(stdout: str) -> dict:
        lines = {}
        for line in stdout.splitlines():
            key, sep, rest = line.partition(": ")
            if sep:
                lines[key] = rest
        return lines

    def key_entry(self, langs: dict) -> dict:
        return {"localizations": {lang: unit for lang, unit in langs.items()}}

    # --- обратное направление: формат ключей и протухшие ключи ---

    def test_non_snake_keys_reported(self):
        # "" и "🔥" — служебные, не сообщаются; прочий не-snake_case — нарушение.
        catalog = {
            "BadKey": self.key_entry({"ru": string_unit("х"), "en": string_unit("x")}),
            "": self.key_entry({"ru": string_unit(""), "en": string_unit("")}),
            "🔥": self.key_entry({"ru": string_unit("🔥"), "en": string_unit("🔥")}),
        }
        root = self.make_repo(['let a = String(localized: "BadKey")'], catalog)
        result = self.run_gate(root)
        self.assertEqual(result.returncode, 1)
        reports = self.reports(result.stdout)
        self.assertIn("BadKey", reports[NOT_SNAKE])
        self.assertNotIn('"🔥"', reports[NOT_SNAKE])
        self.assertNotIn('""', reports[NOT_SNAKE])

    def test_unused_key_reported(self):
        root = self.make_repo(['let a = String(localized: "live_key")'], {"rot_key": self.key_entry({"ru": string_unit("х"), "en": string_unit("x")})})
        result = self.run_gate(root)
        self.assertEqual(result.returncode, 1)
        self.assertIn("rot_key", self.reports(result.stdout)[UNUSED])
        self.assertNotIn("live_key", self.reports(result.stdout)[UNUSED])

    def test_dynamic_literal_and_symbol_count_as_used(self):
        # Ключ лежит в коде литералом вне вызова String(localized:) — используется;
        # ключ через сгенерированный Xcode символ .camelCase — тоже используется.
        catalog = {
            "dyn_key": self.key_entry({"ru": string_unit("х"), "en": string_unit("x")}),
            "sym_key_one": self.key_entry({"ru": string_unit("х"), "en": string_unit("x")}),
            "rot_key": self.key_entry({"ru": string_unit("х"), "en": string_unit("x")}),
        }
        swift = 'let s: String = tab.labelKey == "dyn_key" ? "" : ""\nlet t = String(localized: .symKeyOne)'
        root = self.make_repo([swift], catalog)
        result = self.run_gate(root)
        reports = self.reports(result.stdout)
        self.assertEqual(reports[UNUSED], "rot_key")
        self.assertEqual(result.returncode, 1)

    def test_allowlisted_keys_not_reported(self):
        # Эвристика ключ→символ расходится с генерацией Xcode (a11Y...) —
        # a11y-ключи и системный app_name в allowlist'е скрипта.
        catalog = {k: self.key_entry({"ru": string_unit("х"), "en": string_unit("x")}) for k in ("a11y_open_overview", "a11y_overview_settings", "app_name")}
        root = self.make_repo([], catalog)
        result = self.run_gate(root)
        self.assertEqual(result.returncode, 0, result.stdout)
        reports = self.reports(result.stdout)
        self.assertEqual(reports[UNUSED], "—")
        self.assertEqual(reports[NOT_SNAKE], "—")

    def test_snake_case_clean_on_real_format(self):
        catalog = {"ok_key": self.key_entry({"ru": string_unit("х"), "en": string_unit("x")})}
        root = self.make_repo(['let a = String(localized: "ok_key")'], catalog)
        result = self.run_gate(root)
        self.assertEqual(self.reports(result.stdout)[NOT_SNAKE], "—")

    # --- поиск корня ---

    def test_find_root_from_nested_dir(self):
        module = load_module()
        root = self.make_repo([], {})
        probe = root / ".agents/skills/ios-localization/scripts"
        probe.mkdir(parents=True)
        self.assertEqual(module.find_root(probe), root)
        outside = self.tmp / "not-a-repo"
        outside.mkdir()
        self.assertIsNone(module.find_root(outside))

    def test_copied_skill_discovers_root_without_flags(self):
        # Копия скрипта в чужом дереве (сюжет «навык скопирован в ~/.zcode/skills»)
        # находит корень сама — по маркерной папке, без --root.
        root = self.make_repo(['let a = String(localized: "present_key")'], {"present_key": self.key_entry({"ru": string_unit("х"), "en": string_unit("x")})})
        copy_dir = root / ".agents/skills/ios-localization/scripts"
        copy_dir.mkdir(parents=True)
        copied = copy_dir / SCRIPT.name
        shutil.copy(SCRIPT, copied)
        result = subprocess.run([sys.executable, "-I", str(copied)], capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.reports(result.stdout)[MISSING], "—")

    # --- боевой контракт ---

    def test_missing_key_exit_1(self):
        root = self.make_repo(['let a = String(localized: "absent_key")'], {})
        result = self.run_gate(root)
        self.assertEqual(result.returncode, 1)
        self.assertIn("absent_key", self.reports(result.stdout)[MISSING])

    def test_reports_disjoint(self):
        # Ключ без записи в каталоге попадает только в первый отчёт.
        root = self.make_repo(['let a = String(localized: "ghost_key")'], {})
        result = self.run_gate(root)
        reports = self.reports(result.stdout)
        self.assertIn("ghost_key", reports[MISSING])
        self.assertNotIn("ghost_key", reports[NO_LOC])

    def test_no_loc_inclusion_semantics(self):
        # ru+en достаточно; третья локаль не считается потерей перевода.
        catalog = {
            "ru_only_key": self.key_entry({"ru": string_unit("х")}),
            "three_lang_key": self.key_entry({"ru": string_unit("х"), "en": string_unit("x"), "de": string_unit("y")}),
        }
        root = self.make_repo(['let a = String(localized: "ru_only_key")\nlet b = String(localized: "three_lang_key")'], catalog)
        result = self.run_gate(root)
        reports = self.reports(result.stdout)
        self.assertEqual(reports[MISSING], "—")
        self.assertIn("ru_only_key", reports[NO_LOC])
        self.assertNotIn("three_lang_key", reports[NO_LOC])

    def test_plural_incomplete_reported(self):
        catalog = {
            "bad_pl": self.key_entry({"ru": plural_unit({"one": "х", "other": "х"})}),
            "ok_pl": self.key_entry({"ru": plural_unit({"one": "х", "few": "х", "many": "х", "other": "х"}), "en": plural_unit({"one": "x", "other": "x"})}),
        }
        root = self.make_repo([], catalog)
        result = self.run_gate(root)
        self.assertEqual(result.returncode, 1)
        reports = self.reports(result.stdout)
        self.assertIn("bad_pl[ru]", reports[BAD_PLURAL])
        self.assertNotIn("ok_pl", reports[BAD_PLURAL])

    def test_clean_repo_exit_0(self):
        catalog = {"present_key": self.key_entry({"ru": string_unit("х"), "en": string_unit("x")})}
        root = self.make_repo(['let a = String(localized: "present_key")'], catalog)
        result = self.run_gate(root)
        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertEqual(self.reports(result.stdout), {MISSING: "—", NO_LOC: "—", BAD_PLURAL: "—", NOT_SNAKE: "—", UNUSED: "—"})

    def test_malformed_catalog_json_exit_2(self):
        root = self.tmp / "broken-repo"
        (root / "SwiftUI-MyWorkouts/SwiftUI-MyWorkouts/SupportingFiles").mkdir(parents=True)
        (root / CATALOG_REL).write_text('{"strings": {"a": {},}\n}\n', encoding="utf-8")
        result = self.run_gate(root)
        self.assertEqual(result.returncode, 2)
        self.assertIn("некорректный JSON", result.stderr)

    # --- сбор ключей (первый позиционный аргумент localized:) ---

    def test_named_args_are_not_keys(self):
        catalog = {"good_key": self.key_entry({"ru": string_unit("х"), "en": string_unit("x")})}
        swift = 'let a = String(localized: "good_key", comment: "not_a_key_zzz", table: "InfoPlist")'
        root = self.make_repo([swift], catalog)
        result = self.run_gate(root)
        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertNotIn("not_a_key_zzz", result.stdout)

    def test_multiline_call_and_ternary_counted(self):
        swift = 'let x = String(\n    localized: "ml_key"\n)\nlet y = String(localized: flag ? "t_key" : "f_key")'
        root = self.make_repo([swift], {})
        result = self.run_gate(root)
        missing = self.reports(result.stdout)[MISSING]
        for key in ("ml_key", "t_key", "f_key"):
            self.assertIn(key, missing)

    def test_interpolation_and_dynamic_dropped(self):
        swift = 'let a = String(localized: "count_\\(i)")\nlet b = String(localized: String.LocalizationValue(tab.labelKey))'
        root = self.make_repo([swift], {})
        result = self.run_gate(root)
        self.assertEqual(result.returncode, 0, result.stdout)

    def test_test_targets_not_scanned(self):
        root = self.make_repo([], {})
        tests_dir = root / "SwiftUI-MyWorkouts/SwiftUI-MyWorkoutsTests"
        tests_dir.mkdir()
        (tests_dir / "SomeTests.swift").write_text('let a = String(localized: "test_only_key")', encoding="utf-8")
        result = self.run_gate(root)
        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertNotIn("test_only_key", result.stdout)


if __name__ == "__main__":
    unittest.main()
