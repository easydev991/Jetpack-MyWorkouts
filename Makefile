# Makefile для проекта Jetpack-MyWorkouts

# Цвета и шрифт для вывода в консоль
YELLOW=\033[1;33m
GREEN=\033[1;32m
RED=\033[1;31m
BOLD=\033[1m
RESET=\033[0m

# Флейвор дистрибуции и секреты (см. docs/deployment.md)
FLAVOR ?= github
FLAVOR_TITLE := $(if $(filter rustore,$(FLAVOR)),Rustore,Github)
ifeq ($(filter rustore github,$(FLAVOR)),)
$(error Unknown FLAVOR=$(FLAVOR). Expected: rustore, github)
endif

SECRETS_REPO = git@github.com:easydev991/android-secrets.git
SECRETS_DIR = myworkouts
APP_NAME ?= myworkouts
# Пакет release-smoke: установка/запуск release-APK на эмуляторе
SMOKE_PACKAGE ?= com.myworkouts

## help: Показать это справочное сообщение
help:
	@echo "Доступные команды Makefile:"
	@echo ""
	@sed -n 's/^##//p' ${MAKEFILE_LIST} | \
	awk -F ':' -v bold="$(BOLD)" -v reset="$(RESET)" '{ lines[NR] = $$0; if ($$0 ~ /^ [A-Za-z_]/ && length($$1) - 1 > w) w = length($$1) - 1 } \
	END { for (i = 1; i <= NR; i++) { line = lines[i]; \
	if (line !~ /^ [A-Za-z_]/) { printf "  %s  %s\n", sprintf("%-" w "s", ""), line; continue } \
	nf = split(line, f, ":"); name = f[1]; sub(/^ /, "", name); \
	if (nf == 1) { printf "  %s%s%s\n", bold, name, reset; continue } \
	desc = f[2]; for (j = 3; j <= nf; j++) desc = desc ":" f[j]; \
	printf "  %s%s%s  %s\n", bold, sprintf("%-" w "s", name), reset, desc } }'
	@echo ""

# Сборка проекта
## build: Сборка debug APK. Использование: make build FLAVOR=rustore (по умолчанию FLAVOR=github)
build: _ensure_secrets
	./gradlew assemble$(FLAVOR_TITLE)Debug

## clean: Очистка кеша проекта
clean:
	./gradlew clean

# Тестирование
# $(1) — gradle-задача, $(2) — директория с XML-результатами
# ponytail: report-скрипт запускается ВСЕГДА — иначе при упавших тестах
# список фейлов пришлось бы выковыривать `grep`'ом из Gradle-вывода.
# Статус строки = gradle-status (ошибка сборки или тестов), иначе
# report-status (упавшие тесты → sys.exit(1) внутри скрипта).
# Без `exit`: вызывающие рецепты (android-test и др.) вешают на статус
# строки `|| { <восстановление анимаций>; exit 1; }` — restore должен
# отработать и при падении прогона.
define run_tests
	@zsh scripts/gradle_heartbeat.sh ./gradlew $(1) --console=plain; BUILD_STATUS=$$?; \
	echo ""; \
	python3 scripts/test_report.py $(2); REPORT_STATUS=$$?; \
	if [ $$BUILD_STATUS -ne 0 ]; then \
		printf "$(RED)[FAIL] СБОРКА ПРОВАЛИЛАСЬ (exit=$$BUILD_STATUS) — отчёт может быть от предыдущего прогона$(RESET)\n"; \
		STATUS=$$BUILD_STATUS; \
	else STATUS=$$REPORT_STATUS; fi; \
	[ $$STATUS -eq 0 ]
endef

## test: Запуск unit-тестов (JVM, без устройства) со статистикой в консоли
test: _ensure_secrets
	# Два вызова run_tests — по одному на модуль: отчёт всегда
	# соответствует своему прогону, падение shared-тестов печатает
	# shared-отчёт. Первый вызов покрывает :app (bare `test` = :app);
	# JVM unit-тест-задача :shared — testAndroidHostTest: single-variant
	# KMP-плагин AGP 9 задачу testDebugUnitTest не создаёт (bare `test`
	# внутри :shared тоже отсутствует) — второй вызов только :shared
	$(call run_tests,test,app/build/test-results)
	$(call run_tests,:shared:testAndroidHostTest,shared/build/test-results)

## guard_domain: Guard-тест чистоты домена (DomainPurityTest) — вызывает pre-commit хук
guard_domain: _ensure_secrets
	./gradlew test$(FLAVOR_TITLE)DebugUnitTest --tests "com.myworkouts.domain.DomainPurityTest" --quiet

## guard_conventions: Guard-тесты конвенций (com.myworkouts.guard.*) — правила AGENTS.md как тесты
guard_conventions: _ensure_secrets
	./gradlew test$(FLAVOR_TITLE)DebugUnitTest --tests "com.myworkouts.guard.*" --quiet

## guard: Все guard-тесты: чистота домена + конвенции
guard: guard_domain guard_conventions

## android-test: Запуск интеграционных тестов на Android устройстве со статистикой в консоли. Использование: make android-test FLAVOR=rustore (по умолчанию FLAVOR=github)
# notClass исключает LeakCanary-регрессию (медленный heap-анализ) —
# она гоняется отдельным memory-check; DemoDataSeederTest — тул
# предзаполнения БД для ручных тестов, гоняется отдельным seed-demo-db.
# Список — переменной: сырая запятая внутри $(call) делила бы аргументы
# макроса (notClass ушёл бы обрезанным, хвост — в test_report.py вместо
# директории результатов)
ANDROID_TEST_NOTCLASS := com.myworkouts.ui.screens.root.MemoryLeakRegressionTest,com.myworkouts.tools.DemoDataSeederTest
android-test: _ensure_secrets _ensure_animations_off _require_device
	$(call run_tests,connected$(FLAVOR_TITLE)DebugAndroidTest -Pandroid.testInstrumentationRunnerArguments.notClass=$(ANDROID_TEST_NOTCLASS),app/build/outputs/androidTest-results/connected/debug) || { $(call set_animation_scales,1,warn,"$(YELLOW)[WARN]"); exit 1; }
	@$(call set_animation_scales,1,warn,"$(YELLOW)[WARN]")

## test-one: Точечный прогон одного тестового класса/метода одной командой. Использование: make test-one CLASS=com.myworkouts.domain.DomainPurityTest [METHOD=test_name] [FLAVOR=rustore] (source set — app/src/test, app/src/androidTest или shared/src/commonTest — определяется по файлу класса)
test-one: _ensure_secrets
	python3 scripts/run_test.py --class $(CLASS) $(if $(METHOD),--method $(METHOD)) --flavor $(FLAVOR)

## test-kmp: Гейт :shared — JVM и iOS-таргеты подряд, отчёт с сверкой тест-каунтов обоих каталогов
test-kmp: _ensure_secrets
	$(call run_tests,:shared:testAndroidHostTest,shared/build/test-results/testAndroidHostTest)
	$(call run_tests,:shared:iosSimulatorArm64Test,shared/build/test-results/iosSimulatorArm64Test)
	python3 scripts/test_report.py shared/build/test-results/testAndroidHostTest --min-tests 1 --compare shared/build/test-results/iosSimulatorArm64Test

## memory-check: Прогон LeakCanary-регрессии на эмуляторе (только leak-тесты). Использование: make memory-check FLAVOR=rustore (по умолчанию FLAVOR=github)
memory-check: _ensure_secrets _ensure_animations_off _require_device
	$(call run_tests,connected$(FLAVOR_TITLE)DebugAndroidTest -Pandroid.testInstrumentationRunnerArguments.class=com.myworkouts.ui.screens.root.MemoryLeakRegressionTest,app/build/outputs/androidTest-results/connected/debug) || { $(call set_animation_scales,1,warn,"$(YELLOW)[WARN]"); exit 1; }
	@$(call set_animation_scales,1,warn,"$(YELLOW)[WARN]")

## _require_device: Preflight-проверка adb перед androidTest-прогонами: без живого девайса падаем сразу, а не после долгой сборки
_require_device:
	@adb get-state >/dev/null 2>&1 || { printf "$(RED)Устройство/эмулятор не найден (adb get-state) — запусти эмулятор и проверь 'adb devices'$(RESET)\n"; exit 1; }

## seed-demo-db: Заполнить БД debug-приложения на эмуляторе демо-данными для ручных тестов: 365 дней, приседания ≥5 дней/нед по 10/20 повторов (1–3 подхода), остальные стандартные случайно 5–50 (повторы/секунды). Использование: make seed-demo-db [DAYS=365] [SEED=42] [FLAVOR=github]. Требует пустую БД и установленное приложение; очистка — экран «Ещё» → «Очистить данные»
DAYS ?= 365
SEED ?= 42
seed-demo-db: _ensure_secrets
	@adb get-state >/dev/null 2>&1 || { printf "$(RED)Устройство/эмулятор не найден (adb)$(RESET)\n"; exit 1; }
	@adb shell pm path com.myworkouts >/dev/null 2>&1 || { printf "$(RED)Приложение не установлено — сначала make install$(RESET)\n"; exit 1; }
	@./gradlew assemble$(FLAVOR_TITLE)DebugAndroidTest --console=plain
	adb install -r app/build/outputs/apk/androidTest/$(FLAVOR)/debug/app-$(FLAVOR)-debug-androidTest.apk
	# Ручной am instrument, НЕ connected-задача Gradle: она делает uninstall
	# APK после прогона и стёрла бы данные; uninstall тестового APK ниже
	# снимает только androidTest-пакет, данные приложения остаются.
	# Успех распознаём по '^OK': am instrument всегда exit 0, даже при
	# FAILURES (проверено) — иначе гвард «БД не пуста» выглядел бы успехом
	@OUT=$$(adb shell am instrument -w -e class com.myworkouts.tools.DemoDataSeederTest \
		-e seedDemo true -e days $(DAYS) -e seed $(SEED) \
		com.myworkouts.test/androidx.test.runner.AndroidJUnitRunner); \
	printf "%s\n" "$$OUT"; \
	echo "$$OUT" | grep -q "^OK" || { printf "$(RED)Заполнение не выполнено — см. ошибку выше (например, БД не пуста: очистите на экране «Ещё»)$(RESET)\n"; \
		adb uninstall com.myworkouts.test >/dev/null 2>&1 || true; exit 1; }
	@adb uninstall com.myworkouts.test >/dev/null 2>&1 || true
	@printf "$(GREEN)Демо-данные добавлены (SEED=$(SEED)). Очистка — экран «Ещё» → «Очистить данные»$(RESET)\n"

# Общая механика записи масштабов анимаций; параметризуется значением SCALE.
# Запись сверяется read-back: масштабы умеют сами откатываться уже после
# записи (дрейф на стороне системы эмулятора; наблюдалось 2026-10-08 — это дало
# ×3 к длительности прогонов).
# $(1) — SCALE (0/1), $(2) — флаг строгости: fail → exit 1 (emulator-fast),
# warn → предупреждение без падения (restore, отчёт тестов уже получен),
# $(3) — метка сообщения ([FAIL]/[WARN]).
# ВАЖНО: макрос чисто shell-овый, без $(MAKE) — его можно инлайнить в строки
# с gradle, не превращая `make -n` этих целей в реальный прогон (строки,
# содержащие $(MAKE), make исполняет даже под -n).
define set_animation_scales
	FAILED=0; \
	for k in window_animation transition_animation animator_duration; do \
		adb shell settings put global $${k}_scale $(1); \
		V=$$(adb shell settings get global $${k}_scale | tr -d '\r'); \
		if [ "$$V" != "$(1)" ]; then \
			printf "$(3) $${k}_scale = $$V (ожидалось $(1)) — запись не прижилась$(RESET)\n"; \
			FAILED=1; \
		fi; \
	done; \
	if [ "$$FAILED" != "0" ]; then if [ "$(2)" = "fail" ]; then exit 1; fi; else \
	if [ "$(2)" = "fail" ]; then printf "$(GREEN)Анимации выключены (read-back сверен)$(RESET)\n"; \
	else printf "$(GREEN)Анимации восстановлены (масштабы 1.0)$(RESET)\n"; fi; fi
endef

## emulator-fast: Выключить анимации на запущенном эмуляторе (ускоряет androidTest). Применять после каждого старта эмулятора; android-test чинит их сам перед каждым прогоном
emulator-fast:
	@$(call set_animation_scales,0,fail,"$(RED)[FAIL]")

# дрейф масштабов после записи — чиним перед каждым прогоном (эмулятора нет — no-op)
_ensure_animations_off:
	@if [ "$$(adb get-serialno 2>/dev/null)" = "unknown" ]; then exit 0; fi; \
	$(MAKE) --no-print-directory emulator-fast

# возврат анимаций (масштабы 1.0) после прогона — для визуальной проверки
# экранов на том же эмуляторе; расхождение read-back — предупреждение, не
# ошибка: отчёт тестов уже получен (эмулятора нет — no-op)
_restore_animations:
	@if [ "$$(adb get-serialno 2>/dev/null)" = "unknown" ]; then exit 0; fi
	@$(call set_animation_scales,1,warn,"$(YELLOW)[WARN]")

# Скриншоты для маркетплейса
DEVICE_PNG_DIR := /storage/emulated/0/Android/data/com.myworkouts/files/Pictures/screenshots
META_DIR := fastlane/metadata/android
# Компонент instrumentation: пакет test-APK (namespace) + runner
SCREENSHOTS_COMPONENT := com.myworkouts.screenshots/androidx.test.runner.AndroidJUnitRunner
LOCALES ?= ru-RU en-US

ifeq ($(strip $(LOCALES)),)
$(error LOCALES is empty. Expected: ru-RU en-US)
endif
ifneq ($(filter ru-RU en-US,$(LOCALES)),$(LOCALES))
$(error Unknown LOCALES=$(LOCALES). Expected: ru-RU en-US)
endif

# ponytail: ручной am instrument вместо :screenshot-tests:connectedDebugAndroidTest —
# AGP после connected-прогона УДАЛЯЕТ оба APK, а вместе с приложением
# и его app-specific каталог с PNG (проверено на AGP 9.4.1): adb pull
# после задачи забирал бы пустоту. Собираем/ставим сами, pull — между
# итерациями цикла, анинсталла нет. Успех прогона распознаём по '^OK'
# в выводе: am instrument всегда exit 0, даже при FAILURES (проверено).
# ponytail: `sleep 5` после set-app-locales — гасим системный тост IME
# "Changed the keyboard language..." (LENGTH_LONG ≈3.5 с), иначе он
# ложится на bottom-tab в скриншоте.
# При сбое set-app-locales цикл прекращается, локаль восстанавливается гарантированно.
## screenshots: Сгенерировать скриншоты для локалей LOCALES (по умолчанию ru-RU en-US) в fastlane/metadata
screenshots: _ensure_secrets
	adb root && adb wait-for-device; \
	./gradlew :app:assemble$(FLAVOR_TITLE)Debug :screenshot-tests:assembleDebug --console=plain || exit 1; \
	adb install -r -t app/build/outputs/apk/$(FLAVOR)/debug/app-$(FLAVOR)-debug.apk || exit 1; \
	adb install -r -t screenshot-tests/build/outputs/apk/debug/screenshot-tests-debug.apk || exit 1; \
	adb shell rm -rf $(DEVICE_PNG_DIR); \
	status=0; \
	for locale in $(LOCALES); do \
		printf "$(YELLOW)Локаль $$locale...$(RESET)\n"; \
		adb shell cmd locale set-app-locales com.myworkouts --user 0 --locales $$locale || { status=1; break; }; \
		sleep 5; \
		out=$$(adb shell am instrument -w -e locale $$locale $(SCREENSHOTS_COMPONENT)); \
		printf '%s\n' "$$out"; \
		printf '%s' "$$out" | grep -q '^OK' || status=1; \
		mkdir -p $(META_DIR)/$$locale/images/phoneScreenshots; \
		adb pull $(DEVICE_PNG_DIR)/$$locale/. $(META_DIR)/$$locale/images/phoneScreenshots/ || status=1; \
	done; \
	adb shell cmd locale set-app-locales com.myworkouts --user 0 || status=1; \
	exit $$status

## screenshots-ru: Сгенерировать скриншоты только для ru-RU
screenshots-ru: ; $(MAKE) screenshots LOCALES=ru-RU

## screenshots-en: Сгенерировать скриншоты только для en-US
screenshots-en: ; $(MAKE) screenshots LOCALES=en-US

# iOS-часть (SwiftUI-MyWorkouts, design D7): make вызывает gradle и
# xcodebuild напрямую, fastlane — только скриншоты (ios-screenshots).
# GoogleService-Info.plist не коммитится, но лежит в папке исходников —
# folder-sync включает его в бандл (паритет эталона SwiftUI-Days, где
# configure() безусловный). НА НОВОЙ МАШИНЕ скачать plist из Firebase-консоли
# в SwiftUI-MyWorkouts/SwiftUI-MyWorkouts/ ДО первого запуска: без него
# приложение падает на старте (сборка при этом проходит).
# Канонические симуляторы (design D7): ищутся по имени; если на машине
# нет — создаются с тем же именем по актуальным devicetypes/runtime.
# Канонический runtime — iOS 27.0: на машине бывает несколько симов
# с одним именем и разными рантаймами, «первый по имени» может оказаться
# 17.5, где часть UI-тестов нестабильна
IOS_SIM_OS := 27.0
IOS_SIM_IPHONE_NAME := iPhone 11
IOS_SIM_IPAD_NAME := iPad Pro 11-inch (M5)

# Печатает UDID симулятора с именем $(1) на каноническом runtime
# $(IOS_SIM_OS) (блок «-- iOS 27.0 --» группированного списка); при
# отсутствии создаёт его (devicetype по имени, канонический runtime,
# при его отсутствии — последний iOS-runtime)
define resolve_sim_udid
udid=$$(xcrun simctl list devices available | awk '/^-- iOS $(IOS_SIM_OS) --/{f=1;next} /^-- /{f=0} f' | grep -F "$(1) (" | sed -E 's/.*\(([A-F0-9-]{36})\).*/\1/' | head -n1); \
if [ -z "$$udid" ]; then \
	devtype=$$(xcrun simctl list devicetypes | grep -F "$(1) (" | awk '{print $$NF}' | head -n1); \
	runtime=$$(xcrun simctl list runtimes | grep '^iOS' | grep -F "$(IOS_SIM_OS)" | tail -n1 | awk '{print $$NF}'); \
	if [ -z "$$runtime" ]; then \
		runtime=$$(xcrun simctl list runtimes | grep '^iOS' | tail -n1 | awk '{print $$NF}'); \
	fi; \
	udid=$$(xcrun simctl create "$(1)" "$$devtype" "$$runtime"); \
fi; \
printf '%s\n' "$$udid"
endef

IOS_SIM_IPHONE_UDID = $(call resolve_sim_udid,$(IOS_SIM_IPHONE_NAME))
IOS_SIM_IPAD_UDID = $(call resolve_sim_udid,$(IOS_SIM_IPAD_NAME))
XCODE_PROJECT := SwiftUI-MyWorkouts/SwiftUI-MyWorkouts.xcodeproj
IOS_SCHEME := SwiftUI-MyWorkouts
# fastlane — через Bundler (версия гема зафиксирована Gemfile.lock,
# паритет эталона SwiftUI-Days); Ruby — rbenv по .ruby-version
RUBY_VERSION := $(shell cat .ruby-version)
BUNDLE_EXEC := RBENV_VERSION=$(RUBY_VERSION) bundle exec

## ios-build: Сборка iOS-приложения: xcframework ядра (:shared, только Debug-вариант — полный алиас assembleXCFramework остался архивному флоу) + xcodebuild build (Debug, симулятор iPhone 11 из design D7)
ios-build:
	@printf "$(YELLOW)Собираю SharedKit.xcframework (:shared, Debug)...$(RESET)\n"
	./gradlew :shared:assembleSharedKitDebugXCFramework --console=plain
	@printf "$(YELLOW)Сборка SwiftUI-MyWorkouts (iPhone 11, iOS Simulator)...$(RESET)\n"
	@udid=`$(IOS_SIM_IPHONE_UDID)`; \
	xcodebuild -project $(XCODE_PROJECT) -scheme $(IOS_SCHEME) -sdk iphonesimulator -configuration Debug -destination "platform=iOS Simulator,id=$$udid" build

## ios-test: Тесты iOS: unit (Swift Testing) + UI (XCUITest) на канонических симуляторах iPhone 11 и iPad Pro 11-inch (M5) из design D7
ios-test: ios-build
	@iphone_udid=`$(IOS_SIM_IPHONE_UDID)`; \
	ipad_udid=`$(IOS_SIM_IPAD_UDID)`; \
	for udid in $$iphone_udid $$ipad_udid; do \
		printf "$(YELLOW)iOS-тесты на симуляторе $$udid...$(RESET)\n"; \
		xcodebuild -project $(XCODE_PROJECT) -scheme $(IOS_SCHEME) -sdk iphonesimulator -destination "platform=iOS Simulator,id=$$udid" test || exit 1; \
	done; \
	printf "$(GREEN)iOS-тесты зелёные (iPhone 11 + iPad Pro 11-inch (M5))$(RESET)\n"

## ios-screenshots: Скриншоты ru/en на iPhone 15 Pro Max и iPad Pro 12.9" (6th gen) — fastlane-лейн screenshots
ios-screenshots:
	@if [ ! -f fastlane/Fastfile ]; then \
		printf "$(RED)fastlane/Fastfile не найден$(RESET)\n"; \
		exit 1; \
	fi
	@if [ ! -f Gemfile.lock ]; then \
		printf "$(RED)Gemfile.lock не найден — выполни bundle lock (паритет эталона SwiftUI-Days)$(RESET)\n"; \
		exit 1; \
	fi
	@printf "$(YELLOW)Запуск fastlane-лейна screenshots (bundle exec, версия из Gemfile.lock)...$(RESET)\n"
	$(BUNDLE_EXEC) fastlane screenshots

## upload-screenshots: Загрузить существующие iOS-скриншоты в App Store Connect (лейн upload_screenshots)
upload-screenshots:
	@if [ ! -f fastlane/Fastfile ]; then \
		printf "$(RED)fastlane/Fastfile не найден$(RESET)\n"; \
		exit 1; \
	fi
	@printf "$(YELLOW)Загрузка скриншотов в App Store Connect...$(RESET)\n"
	$(BUNDLE_EXEC) fastlane upload_screenshots

## testflight: Собрать и отправить сборку iOS в TestFlight (лейн build_and_upload: match + bump номера сборки + upload + локальный откат версии)
testflight:
	@if [ ! -f fastlane/Fastfile ]; then \
		printf "$(RED)fastlane/Fastfile не найден$(RESET)\n"; \
		exit 1; \
	fi
	@printf "$(YELLOW)Сборка и публикация в TestFlight...$(RESET)\n"
	$(BUNDLE_EXEC) fastlane build_and_upload

## fastlane: Запустить меню команд fastlane (интерактивный выбор лейна)
fastlane:
	@if [ ! -f fastlane/Fastfile ]; then \
		printf "$(RED)fastlane/Fastfile не найден$(RESET)\n"; \
		exit 1; \
	fi
	@printf "$(YELLOW)Запуск меню команд fastlane...$(RESET)\n"
	$(BUNDLE_EXEC) fastlane

# bundle outdated выходит с кодом 1 и при наличии обновлений, и при ошибке, а старый
# bundler пишет текст ошибки в stdout — обновление подтверждает только строка
# parseable "fastlane (newest ...)". stderr не прячем: там прогресс и текст ошибки.
## update_fastlane: Обновить только fastlane и его зависимости
update_fastlane:
	@printf "$(YELLOW)Проверка обновлений fastlane (bundle outdated, до пары минут)...$(RESET)\n"; \
	txt="$$( $(BUNDLE_EXEC) bundle outdated fastlane --parseable)"; status=$$?; \
	txt="$$(printf '%s\n' "$$txt" | grep .)"; \
	if printf '%s\n' "$$txt" | grep -q '^fastlane (newest '; then \
		printf "$(YELLOW)Есть обновления: %s$(RESET)\n" "$$txt"; \
		printf "$(YELLOW)Обновление fastlane (bundle update)...$(RESET)\n"; \
		$(BUNDLE_EXEC) bundle update fastlane || exit $$?; \
		printf "$(GREEN)fastlane обновлён до версии %s вместе с зависимостями. Не забудьте закоммитить новый Gemfile.lock!$(RESET)\n" "$$(grep '^ *fastlane (' Gemfile.lock | head -1 | awk -F'[()]' '{print $$2}')"; \
	elif [ "$$status" -ne 0 ]; then \
		printf "$(RED)bundle outdated завершился с ошибкой (exit $$status)%s$(RESET)\n" "$${txt:+: $$txt}"; \
		exit 1; \
	else \
		printf "$(GREEN)Обновлений нет, fastlane %s$(RESET)\n" "$$(grep '^ *fastlane (' Gemfile.lock | head -1 | awk -F'[()]' '{print $$2}')"; \
	fi

## scripts-test: Запуск unit-тестов Python-скриптов (каталоги — параллельно)
# Каталоги независимы (каждый тест работает в своём tmpdir), поэтому гоняются
# параллельно рекурсивным make -j; падение любого каталога валит цель. Один
# каталог — одна явная под-цель: шаблонные правила для phony-целей Make 3.81
# не строит.
UNITTEST_DIRS := scripts tools/release/scripts .agents/skills/ios-localization/scripts
define unittest_dir_target
unittest-$(subst /,_,$1):
	python3 -m unittest discover -s $1 -p "*_test.py"
endef
$(foreach d,$(UNITTEST_DIRS),$(eval $(call unittest_dir_target,$(d))))
scripts-test:
	@$(MAKE) --no-print-directory -j4 $(foreach d,$(UNITTEST_DIRS),unittest-$(subst /,_,$(d)))
	@if [ -d .zcode/hooks ]; then python3 -m unittest discover -s .zcode/hooks -p "*_test.py"; fi
.PHONY: $(foreach d,$(UNITTEST_DIRS),unittest-$(subst /,_,$(d)))

# Анализ кода
## lint: Запуск ktlint, detekt, Android Lint и markdownlint (проверка)
lint: _ensure_secrets
	./gradlew ktlintCheck app:detekt :shared:detekt :app:lintGithubDebug :app:lintRustoreDebug
	@if command -v markdownlint >/dev/null 2>&1; then \
		markdownlint "**/*.md"; \
	else \
		echo "$(YELLOW)markdownlint-cli не установлен. Для установки: npm install -g markdownlint-cli$(RESET)"; \
	fi

## format: Форматирование кода (ktlint + detekt с исправлениями) и Markdown-файлов
format:
	./gradlew ktlintFormat
	./gradlew app:detekt :shared:detekt -Pdetekt.autoCorrect=true
	@if command -v markdownlint >/dev/null 2>&1; then \
		markdownlint --fix "**/*.md"; \
	else \
		echo "$(YELLOW)markdownlint-cli не установлен. Для установки: npm install -g markdownlint-cli$(RESET)"; \
	fi

## format-ios: Форматирование Swift-кода (swiftformat .) — iOS-часть, отдельно от Android-format
format-ios: _check_swiftformat
	@printf "$(YELLOW)Форматирование Swift-кода...$(RESET)\n"
	@swiftformat .
	@printf "$(GREEN)Форматирование Swift-кода завершено!$(RESET)\n"

## lint-ios-l10n: Проверка дрейфа локализации iOS (ключи кода против каталога .xcstrings)
lint-ios-l10n:
	python3 -I .agents/skills/ios-localization/scripts/check_xcstrings_drift.py

# Сборка и запуск всех проверок
## check: Полная проверка (сборка + тесты + линтер)
check: build test
	./gradlew ktlintCheck detekt :app:lintGithubDebug :app:lintRustoreDebug
	# Гейт iOS-компиляции :shared: guard и линтеры java.*-протечку в
	# commonMain не ловят, без неё «iOS собирает домен» дрейфует до фазы 2
	./gradlew :shared:compileKotlinIosArm64 :shared:compileKotlinIosSimulatorArm64

## check-ios: Полная iOS-проверка: Release-сборка на generic-симуляторе (fresh derived data, лог во временный файл) + check-var-let + check-compiler-warnings + check-swift-standards (my-tools, по одному логу). Без my-tools — явная ошибка-подсказка. Линковка SharedKit на generic-дестинэйшне известна падающей (x86_64-срез) — приёмка по compile-стадии лога
check-ios:
	@if ! command -v check-var-let-for-petprojects >/dev/null 2>&1 || ! command -v check-compiler-warnings-for-petprojects >/dev/null 2>&1 || ! command -v check-swift-standards-for-petprojects >/dev/null 2>&1; then \
		printf "$(RED)my-tools не установлен: команды check-*-for-petprojects не найдены в PATH.$(RESET)\n"; \
		printf "$(RED)Установи my-tools (install.sh из репозитория my-tools) и повтори.$(RESET)\n"; \
		exit 1; \
	fi
	@tmp=$$(mktemp -d); \
	log="$$tmp/ios-build.log"; \
	printf "$(YELLOW)Release-сборка iOS (лог: $$log)...$(RESET)\n"; \
	xcodebuild -project $(XCODE_PROJECT) -scheme $(IOS_SCHEME) -configuration Release -destination 'generic/platform=iOS Simulator' -derivedDataPath "$$tmp/derived" > "$$log" 2>&1; \
	build_rc=$$?; \
	if grep -qE '\.swift:[0-9]+:[0-9]+: error: ' "$$log"; then \
		printf "$(RED)Swift-ошибки компиляции — лог сохранён: $$log$(RESET)\n"; \
		tail -n 40 "$$log"; \
		exit 1; \
	fi; \
	if ! grep -qE 'SwiftCompile|CompileSwift|SwiftEmitModule' "$$log"; then \
		printf "$(RED)compile-стадия в логе неполная — лог сохранён: $$log$(RESET)\n"; \
		tail -n 40 "$$log"; \
		exit 1; \
	fi; \
	if [ "$$build_rc" -ne 0 ]; then \
		printf "$(YELLOW)Сборка вернула $$build_rc — известный x86_64-фейл линковки SharedKit на generic-симуляторе, чекеры идут по compile-стадии лога$(RESET)\n"; \
	fi; \
	ret=0; \
	printf "$(YELLOW)check-var-let по логу...$(RESET)\n"; \
	check-var-let-for-petprojects "$$log" || ret=1; \
	printf "$(YELLOW)check-compiler-warnings по логу...$(RESET)\n"; \
	check-compiler-warnings-for-petprojects "$$log" || ret=1; \
	check-swift-standards-for-petprojects --repo SwiftUI-MyWorkouts || ret=1; \
	[ "$$ret" -ne 0 ] || { rm -f "$$log"; rm -rf "$$tmp"; }; \
	exit $$ret

# Установка приложения
## install: Установка debug APK на устройство. Использование: make install FLAVOR=rustore (по умолчанию FLAVOR=github)
install: _ensure_secrets
	./gradlew install$(FLAVOR_TITLE)Debug

# Релизная сборка и секреты
## _load_secrets: Загрузить секреты из SSH-репозитория во временную директорию
_load_secrets:
	@printf "$(YELLOW)Загрузка секретов из репозитория по SSH...$(RESET)\n"
	@TEMP_DIR=$$(mktemp -d); \
	trap "rm -rf $$TEMP_DIR" EXIT; \
	printf "$(YELLOW)Клонирую репозиторий $(SECRETS_REPO)...$(RESET)\n"; \
	if ! git clone --depth 1 $(SECRETS_REPO) "$$TEMP_DIR" 2>/dev/null; then \
		printf "$(RED)Ошибка: не удалось клонировать репозиторий$(RESET)\n"; \
		printf "$(YELLOW)Проверьте SSH-доступ к GitHub: ssh -T git@github.com$(RESET)\n"; \
		exit 1; \
	fi; \
	mkdir -p .secrets; \
	cp -r "$$TEMP_DIR/$(SECRETS_DIR)/*" .secrets/ 2>/dev/null || cp -r "$$TEMP_DIR/$(SECRETS_DIR)"/* .secrets/; \
	sed -i.tmp 's|^KEYSTORE_FILE=.*|KEYSTORE_FILE=.secrets/keystore/$(APP_NAME)-release.keystore|' .secrets/secrets.properties && rm -f .secrets/secrets.properties.tmp; \
	cp -f .secrets/google-services.json app/google-services.json; \
	printf "$(GREEN)Секреты загружены успешно$(RESET)\n"

## _ensure_secrets: Обёртка над _load_secrets — клонирует секреты, если нет .secrets/ или app/google-services.json
_ensure_secrets:
	@if [ ! -d .secrets ] || [ ! -f app/google-services.json ]; then $(MAKE) _load_secrets; fi

# Гейт SKIP_SMOKE — общий хвост apk/rustore/rustore-draft: смоук release
# или пропуск с предупреждением.
define maybe_release_smoke
	@if [ -z "$(SKIP_SMOKE)" ]; then $(MAKE) release-smoke FLAVOR=$(FLAVOR); else \
		printf "$(YELLOW)SKIP_SMOKE=1 — release-smoke пропущен$(RESET)\n"; \
	fi
endef

## apk: Создать подписанный release APK (без повышения версии). Использование: make apk FLAVOR=rustore (по умолчанию FLAVOR=github). Файл: $(APP_NAME){VERSION_CODE}.apk в корне репо
apk: _ensure_secrets
	@printf "$(YELLOW)Создаю релизный APK ($(FLAVOR))...$(RESET)\n"
	@./gradlew assemble$(FLAVOR_TITLE)Release --console=plain
	@VERSION_CODE=$$(grep "^VERSION_CODE=" gradle.properties | cut -d'=' -f2); \
	VERSION_NAME=$$(grep "^VERSION_NAME=" gradle.properties | cut -d'=' -f2); \
	OUTPUT_FILE="$(APP_NAME)$$VERSION_CODE.apk"; \
	cp app/build/outputs/apk/$(FLAVOR)/release/app-$(FLAVOR)-release.apk "$$OUTPUT_FILE"; \
	printf "$(GREEN)APK создан: $$OUTPUT_FILE$(RESET)\n"; \
	printf "$(YELLOW)Версия: $$VERSION_NAME (build $$VERSION_CODE)$(RESET)\n"
	@$(call maybe_release_smoke)

# release-smoke: смоук-гейт release-сборки на эмуляторе — ловит release-only
# регрессии (resource shrinking вырезает динамические ресурсы, R8-правила),
# невидимые debug-тестам (прецедент: краш 1.4.0 на строках exercise_*).
## release-smoke: Смоук release-APK на эмуляторе: собрать, установить, запустить, убедиться в отсутствии краша при старте, снести приложение. Использование: make release-smoke FLAVOR=rustore (по умолчанию github). Требует запущенный эмулятор; СТИРАЕТ данные $(SMOKE_PACKAGE) на эмуляторе (демо-данные: make install && make seed-demo-db). Вызывается автоматически из apk/rustore/rustore-draft; SKIP_SMOKE=1 — пропустить
release-smoke: _ensure_secrets _require_device
	@printf "$(YELLOW)Смоук release-APK ($(FLAVOR)): сборка...$(RESET)\n"
	@./gradlew assemble$(FLAVOR_TITLE)Release --console=plain
	@OUTPUT_FILE="app/build/outputs/apk/$(FLAVOR)/release/app-$(FLAVOR)-release.apk"; \
	[ -f "$$OUTPUT_FILE" ] || { printf "$(RED)Release-APK не найден: $$OUTPUT_FILE$(RESET)\n"; exit 1; }; \
	printf "$(YELLOW)Устанавливаю $$OUTPUT_FILE на эмулятор...$(RESET)\n"; \
	adb uninstall $(SMOKE_PACKAGE) >/dev/null 2>&1; \
	adb install "$$OUTPUT_FILE" >/dev/null || { printf "$(RED)Установка $$OUTPUT_FILE не удалась$(RESET)\n"; exit 1; }; \
	adb logcat -c; \
	printf "$(YELLOW)Запускаю и жду 8 с...$(RESET)\n"; \
	adb shell am start -n $(SMOKE_PACKAGE)/.MainActivity >/dev/null; \
	sleep 8; \
	PID=$$(adb shell pidof $(SMOKE_PACKAGE) | tr -d '\r'); \
	CRASHES=$$(adb logcat -d -b crash 2>/dev/null | grep -c "$(SMOKE_PACKAGE)" || true); \
	if [ -z "$$PID" ] || [ "$$CRASHES" != "0" ]; then \
		printf "$(RED)СМОУК ПРОВАЛЕН ($(FLAVOR)): процесс $$(if [ -z "$$PID" ]; then echo 'не жив'; else echo жив; fi), записей краша: $$CRASHES$(RESET)\n"; \
		adb logcat -d -b crash 2>/dev/null | tail -40; \
	else \
		printf "$(GREEN)Смоук пройден: release ($(FLAVOR)) запустился без краша$(RESET)\n"; \
	fi; \
	adb shell am force-stop $(SMOKE_PACKAGE) >/dev/null 2>&1; \
	adb uninstall $(SMOKE_PACKAGE) >/dev/null 2>&1; \
	if [ -z "$$PID" ] || [ "$$CRASHES" != "0" ]; then exit 1; fi; \
	printf "$(YELLOW)Данные $(SMOKE_PACKAGE) на эмуляторе стёрты — при необходимости: make install && make seed-demo-db$(RESET)\n"

# Подготовка к публикации
# VERSION_NAME и _WHATS_NEW_FILE используются target-ами whats-new,
# rustore, rustore-draft. Берутся из gradle.properties при каждом запуске.
VERSION_NAME := $(shell grep '^VERSION_NAME=' gradle.properties | cut -d= -f2)
_WHATS_NEW_FILE := fastlane/metadata/android/ru-RU/whats_new/$(VERSION_NAME).txt

# App-специфичные значения публикации: единственное место в репо с
# идентификатором приложения — скрипты в tools/release (тулкит
# android-release-toolkit) генерик. RUSTORE_APP_ID экспортируется: без export
# make-переменная не попадает в env рецепта, и скрипт упадёт на guard.
RUSTORE_APP_ID ?= com.myworkouts
export RUSTORE_APP_ID

# Общий prerequisite для rustore и rustore-draft: инкремент VERSION_CODE,
# build AAB, upload Crashlytics mapping, копирование в корень.
_rustore_build_aab: _ensure_secrets
	@printf "$(YELLOW)Увеличиваю VERSION_CODE...$(RESET)\n"
	@CURRENT_VERSION_CODE=$$(grep "^VERSION_CODE=" gradle.properties | cut -d'=' -f2); \
	NEW_VERSION_CODE=$$((CURRENT_VERSION_CODE + 1)); \
	sed -i.tmp "s/^VERSION_CODE=.*/VERSION_CODE=$$NEW_VERSION_CODE/" gradle.properties && rm -f gradle.properties.tmp; \
	printf "$(GREEN)VERSION_CODE обновлен с $$CURRENT_VERSION_CODE на $$NEW_VERSION_CODE$(RESET)\n"
	@printf "$(YELLOW)Создаю релиз-сборку (AAB)...$(RESET)\n"
	@./gradlew bundleRustoreRelease uploadCrashlyticsMappingFileRustoreRelease --console=plain
	@VERSION_CODE=$$(grep "^VERSION_CODE=" gradle.properties | cut -d'=' -f2); \
	OUTPUT_FILE="$(APP_NAME)$$VERSION_CODE.aab"; \
	cp app/build/outputs/bundle/rustoreRelease/app-rustore-release.aab "$$OUTPUT_FILE"; \
	printf "$(GREEN)AAB создан и mapping files загружены в Firebase: $$OUTPUT_FILE$(RESET)\n"
	@printf "$(YELLOW)Версия для публикации: $$(grep "^VERSION_NAME=" gradle.properties | cut -d'=' -f2)$(RESET)\n"

## whats-new: Сгенерировать fastlane/metadata/android/ru-RU/whats_new/<VERSION>.txt из git log
##   Если файл уже существует — печатает содержимое и НЕ перезаписывает.
##   Используется автоматически как prerequisite для rustore/rustore-draft.
whats-new:
	@./tools/release/scripts/_generate_whats_new.sh "$(VERSION_NAME)" "$(_WHATS_NEW_FILE)"

## rustore: Собрать AAB и опубликовать в RuStore (смоук release на эмуляторе, затем auth → draft → upload → commit). Файл: $(APP_NAME){VERSION_CODE}.aab
##   SKIP_PUBLISH=1 — собрать AAB без загрузки в RuStore (escape hatch для локальной отладки)
rustore: _rustore_build_aab whats-new
	@$(call maybe_release_smoke)
	@VERSION_CODE=$$(grep "^VERSION_CODE=" gradle.properties | cut -d'=' -f2); \
	OUTPUT_FILE="$(APP_NAME)$$VERSION_CODE.aab"; \
	if [ -z "$(SKIP_PUBLISH)" ]; then \
		printf "$(YELLOW)Загружаю в RuStore...$(RESET)\n"; \
		./tools/release/scripts/rustore_publish.sh .secrets/rustore-credentials.json "$$OUTPUT_FILE"; \
	else \
		printf "$(YELLOW)SKIP_PUBLISH=1 — пропускаю загрузку в RuStore. AAB готов: $$OUTPUT_FILE$(RESET)\n"; \
	fi

## rustore-draft: Собрать AAB и создать черновик в RuStore (смоук release на эмуляторе, без отправки на модерацию).
##   Используется для двухшагового workflow: draft → проверка в Console → make rustore-commit VID=<vid>.
rustore-draft: _rustore_build_aab whats-new
	@$(call maybe_release_smoke)
	@VERSION_CODE=$$(grep "^VERSION_CODE=" gradle.properties | cut -d'=' -f2); \
	OUTPUT_FILE="$(APP_NAME)$$VERSION_CODE.aab"; \
	printf "$(YELLOW)Загружаю в RuStore (auth → draft → upload, без commit)...$(RESET)\n"; \
	RUSTORE_MODE=upload ./tools/release/scripts/rustore_publish.sh .secrets/rustore-credentials.json "$$OUTPUT_FILE"; \
	VID=$$(cat .secrets/.last_rustore_vid 2>/dev/null); \
	printf "\n$(GREEN)Черновик создан в RuStore Console: VID=%s$(RESET)\n" "$$VID"; \
	printf "Следующий шаг: $(YELLOW)make rustore-commit VID=%s$(RESET)\n" "$$VID"

## rustore-commit: Отправить черновик VID=<versionId> на модерацию.
##   Использование: make rustore-commit VID=12345
rustore-commit:
	@if [ -z "$(VID)" ]; then \
		echo "usage: make rustore-commit VID=<versionId>" >&2; \
		echo "Найдите versionId в RuStore Console → Черновики." >&2; \
		exit 1; \
	fi
	@printf "$(YELLOW)Отправляю черновик VID=$(VID) на модерацию...$(RESET)\n"
	RUSTORE_MODE=commit RUSTORE_VID=$(VID) ./tools/release/scripts/rustore_publish.sh \
		.secrets/rustore-credentials.json ""

# Настройка окружения
## setup: Установка и настройка инструментов для локальной разработки (JDK, markdownlint-cli, swiftformat, swiftlint, git hooks)
setup:
	@$(MAKE) _check_jdk
	@$(MAKE) _check_markdownlint
	@$(MAKE) _check_swiftformat
	@$(MAKE) _check_swiftlint
	@$(MAKE) setup_git_hooks

## _check_swiftlint: Проверка swiftlint (нет бинаря — установка через brew, нет brew — понятная ошибка)
_check_swiftlint:
	@printf "$(YELLOW)Проверка swiftlint...$(RESET)\n"
	@if ! command -v swiftlint >/dev/null 2>&1; then \
		if command -v brew >/dev/null 2>&1; then \
			printf "Установка swiftlint через Homebrew...\n"; \
			brew install swiftlint; \
		else \
			printf "$(RED)Ошибка: swiftlint не найден, а Homebrew отсутствует. Установите Homebrew (https://brew.sh) и выполните 'brew install swiftlint'$(RESET)\n"; \
			exit 1; \
		fi; \
	else \
		printf "$(GREEN)swiftlint уже установлен$(RESET)\n"; \
	fi

## _check_jdk: Проверка JDK 17 (требование сборки и detekt)
_check_jdk:
	@printf "\n"
	@printf "$(YELLOW)Проверка JDK 17...$(RESET)\n"
	@if [ -n "$$JAVA_HOME" ] && [ -x "$$JAVA_HOME/bin/java" ]; then \
		JAVA_BIN="$$JAVA_HOME/bin/java"; \
	else \
		JAVA_BIN="java"; \
	fi; \
	JAVA_VERSION=$$($$JAVA_BIN -version 2>&1 | head -n 1 | sed -E 's/.*"([0-9]+).*/\1/'); \
	if [ "$$JAVA_VERSION" = "17" ]; then \
		printf "$(GREEN)JDK 17 найден: $$JAVA_BIN$(RESET)\n"; \
	else \
		printf "$(RED)Ошибка: требуется JDK 17, найдена версия '$${JAVA_VERSION:-неизвестно}' ($$JAVA_BIN)$(RESET)\n"; \
		printf "$(YELLOW)Проверьте JAVA_HOME: $$JAVA_HOME$(RESET)\n"; \
		exit 1; \
	fi

## _check_markdownlint: Проверка наличия markdownlint-cli
_check_markdownlint:
	@printf "\n"
	@printf "$(YELLOW)Проверка markdownlint-cli...$(RESET)\n"
	@if ! command -v npm >/dev/null 2>&1; then \
		printf "$(RED)Ошибка: Node.js/npm не установлен. Установите Node.js с https://nodejs.org/$(RESET)\n"; \
		exit 1; \
	fi
	@if ! command -v markdownlint >/dev/null 2>&1; then \
		printf "Установка markdownlint-cli...\n"; \
		npm install -g markdownlint-cli; \
	else \
		printf "$(GREEN)markdownlint-cli уже установлен$(RESET)\n"; \
	fi

## _check_swiftformat: Проверка swiftformat (нет бинаря — установка через brew, нет brew — понятная ошибка)
_check_swiftformat:
	@printf "$(YELLOW)Проверка swiftformat...$(RESET)\n"
	@if ! command -v swiftformat >/dev/null 2>&1; then \
		if command -v brew >/dev/null 2>&1; then \
			printf "Установка swiftformat через Homebrew...\n"; \
			brew install swiftformat; \
		else \
			printf "$(RED)Ошибка: swiftformat не найден, а Homebrew отсутствует. Установите Homebrew (https://brew.sh) и выполните 'brew install swiftformat'$(RESET)\n"; \
			exit 1; \
		fi; \
	else \
		printf "$(GREEN)swiftformat уже установлен$(RESET)\n"; \
	fi

# Документация
## update_readme_versions: Обновить бейджи версий в README.md (Kotlin, Android SDK, Gradle, AGP)
update_readme_versions:
	@printf "$(YELLOW)Обновляю версии в README.md...$(RESET)\n"
	@bash "$$(git rev-parse --show-toplevel)/scripts/update_readme_versions.sh" "$$(git rev-parse --show-toplevel)"
	@printf "$(GREEN)Версии обновлены успешно$(RESET)\n"

## setup_git_hooks: Настроить Git hooks (schema-guard Room, домен-guard, версии в README, pre-push swiftformat)
setup_git_hooks:
	@printf "$(YELLOW)Настройка Git hooks...$(RESET)\n"
	@if [ ! -f ".githooks/pre-commit" ]; then \
		printf "$(RED)Файл .githooks/pre-commit не найден$(RESET)\n"; \
		exit 1; \
	fi
	@if [ ! -f ".githooks/pre-push" ]; then \
		printf "$(RED)Файл .githooks/pre-push не найден$(RESET)\n"; \
		exit 1; \
	fi
	@chmod +x .githooks/pre-commit .githooks/pre-push
	@git config core.hooksPath .githooks
	@printf "$(GREEN)Git hooks настроены: core.hooksPath = .githooks$(RESET)\n"
	@printf "$(YELLOW)Теперь pre-commit хук проверяет схемы Room (bump версии) и чистоту домена и обновляет версии в README.md, pre-push — форматирование Swift (swiftformat --lint) и идиоматику (swiftlint, ошибки блокируют)$(RESET)\n"

# Запуск всех задач
## all: Полная проверка (сборка + тесты + линтер) и установка APK на устройство
all: check install

.PHONY: help build clean test test-one test-kmp guard guard_domain guard_conventions scripts-test lint format format-ios lint-ios-l10n check check-ios install all android-test memory-check emulator-fast seed-demo-db _ensure_animations_off screenshots screenshots-ru screenshots-en ios-build ios-test ios-screenshots upload-screenshots testflight fastlane setup _check_jdk _check_markdownlint _check_swiftformat _check_swiftlint update_readme_versions setup_git_hooks apk _ensure_secrets _restore_animations _load_secrets rustore rustore-draft rustore-commit whats-new _rustore_build_aab update_fastlane
