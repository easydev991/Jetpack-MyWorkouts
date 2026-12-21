# Эмулятор Android — проектные правила

- **Регрессионное UI-тестирование** — канонический путь: `make android-test`
  (Compose UI Tests в `app/src/androidTest/`). Интерактивные UI-тулы — для
  ad-hoc проверок, не для автоматизации.
- **Gradle-сборка и тесты** — через `bash` (`./gradlew ...`, `make ...`),
  не через UI-тулы. Быстрый цикл «собрал–поставил–запустил» —
  `android_build_and_run`.
- **После старта эмулятора** (`android_start_emulator`) — `make emulator-fast`
  (выключает анимации; детали — `.agents/rules/test-execution.md`).
- **UI-взаимодействие** — тулы плагина android-emulator: `android_ui_describe`
  (дерево элементов, брать `index`), `android_ui_resolve` (текст/content-desc/
  resource-id → координаты), `android_ui_tap` / `android_ui_swipe` /
  `android_ui_type_text` / `android_ui_keyevent`. Координаты — из
  describe/resolve, не «на глаз» по скриншоту.
- **Прямое взаимодействие с девайсами** (Android-эмулятор и iOS-симулятор) —
  сервер `mobile-mcp`: workflow devices → launch → `list_elements_on_screen`
  → тап по `@ref` (сначала элементы — потом действия; refs валидны до
  навигации); список инструментов сервер инжектит сам. Подробный workflow —
  навык `mobile-mcp-ui`.
- **Скриншот** — `android_screenshot` (PNG в ответе тула) или
  `mobile_save_screenshot` (снимок в файл).
- **Логи** — `android_logs` (фильтр по applicationId) или `adb logcat` через bash.
- **Установка APK** — `android_install_app`; удаление — `adb uninstall
  <package>` через bash (тулы удаления в плагине нет).
- **Останов приложения** — `android_terminate_app` (force-stop процесса,
  не удаление: приложение остаётся установленным).
- **Если тулы недоступны** — фоллбек на `adb` через `bash`: проверь
  `adb devices`; если девайс есть — `adb shell input tap X Y`,
  `adb shell screencap -p /sdcard/...` и т.п. Пустой список — эмулятор
  не запущен.
