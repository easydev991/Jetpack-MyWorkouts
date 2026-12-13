# Правила запуска тестов в Jetpack-MyWorkouts

## Главное правило: один прогон → один отчёт

`make test`, `make android-test` и `make memory-check` **уже** запускают
`scripts/test_report.py`
и печатают статистику и список каждого упавшего `ClassName::testName`.
Повторный `make` или `find … -name 'TEST-*.xml'` ради чтения того же
отчёта — **запрещено** (JVM ~30 c, androidTest 2+ минуты; повторы — лишние
минуты и двойная нагрузка на эмулятор). XML лежат на диске (`make clean`
стирает) — перечитать без нового прогона:

```bash
python3 scripts/test_report.py app/build/test-results                                  # JVM
python3 scripts/test_report.py app/build/outputs/androidTest-results/connected/debug   # androidTest
```

## Flavors: только по одному

НЕЛЬЗЯ запускать оба флейвора в одной команде
(`make android-test FLAVOR=rustore && make android-test FLAVOR=github`).
Один прогон — один флейвор; следующий — отдельной командой после полного
завершения предыдущей.

## Команды

```bash
make test           # JVM (JUnit 5) — XML в app/build/test-results/
make android-test   # androidTest (JUnit 4) на эмуляторе
make memory-check   # только LeakCanary-тест (нужен эмулятор)
```

- **Точечный прогон** в разработке — класс затронутого экрана, одной
  командой: `make test-one CLASS=<FQN> [METHOD=<имя>] [FLAVOR=rustore]`.
  Source set (JVM / androidTest / commonTest `:shared`) определяется по
  файлу класса; прогон идёт с `--rerun-tasks`, отчёт проверяется на
  непустоту и свежесть автоматически (0 тестов и старый XML — ошибка).
  Сырые gradle-команды и синтаксис фильтров — `references/running-tests.md`
  обоих скиллов.
- **Гейт `:shared`** — `make test-kmp`: JVM и iOS-таргеты подряд со
  сверкой тест-каунтов (0 тестов и расхождение таргетов — ошибка).
- **Полный прогон** — перед коммитом задачи и перед релизом (ловит
  регрессии в соседних экранах). Полный `make android-test` не гоняет
  leak-регрессию (исключена `notClass`-фильтром) — перед релизом
  добавить `make memory-check`.
- **Отладка без отчёта** — `./gradlew … --info`; проверка результатов всё
  равно через `test_report.py` по XML, не через повторный `make`.
- **`make -n <цель>` — не dry-run для целей с `$(MAKE)` в строках**:
  make реально исполняет такие строки (GNU make так обходит рекурсивный
  make), т.е. `make -n android-test` запускает полный connected-прогон.
- **Упали** — список фейлов в выводе отчёта; детали — HTML
  `app/build/reports/tests/.../index.html`.
- **Эмулятор** — нужен подключённый (`adb devices`); без девайса androidTest
  не запустятся — ожидаемо, не повторять попытки. После старта эмулятора —
  `make emulator-fast` (выключает анимации со сверкой read-back);
  `android-test` чинит их сам перед каждым прогоном (`_ensure_animations_off`),
  вручную вызывать `emulator-fast` обязательно только для скорости первого
  прогона. Симптом дрейфа масштабов (сами откатываются в 1.0): UI-тесты
  втрое дольше обычного → `adb shell settings get global animator_duration_scale`
  (и соседние). Краткий всплеск CPU эмулятора во время UI-теста — норма.

## Полные руководства

- `kotlin-testing/SKILL.md` — JVM unit-тесты, Fake-репозитории, MockK.
- `kotlin-ui-testing/SKILL.md` — androidTest, Compose Testing, Room in-memory.
- `kmp-testing/SKILL.md` (`.agents/skills/`) — commonTest `:shared`,
  kotlin.test, `testAndroidHostTest`/`iosSimulatorArm64Test`.
