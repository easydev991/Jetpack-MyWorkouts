#!/bin/zsh
# Обёртка gradle с heartbeat: пока идёт молчаливая фаза (сборка, ожидание
# девайса), раз в 30 c печатает краткую сводку текущей задачи — долгие
# прогоны перестают выглядеть зависанием. Полный вывод — во временный лог;
# в консоль попадает только хвост: 3 строки при успехе, 80 при падении.
# Использование: zsh scripts/gradle_heartbeat.sh ./gradlew <args...>

log="$(mktemp -t gradle-heartbeat)"
"$@" >"$log" 2>&1 &
pid=$!
elapsed=0
while kill -0 "$pid" 2>/dev/null; do
	sleep 30
	elapsed=$((elapsed + 30))
	task=$(grep -a '^> Task ' "$log" | tail -1 | cut -c1-100)
	printf '[heartbeat +%ss] %s\n' "$elapsed" "${task:- gradle стартует...}"
done
wait "$pid"
rc=$?
if [ "$rc" -eq 0 ]; then
	tail -3 "$log"
else
	tail -80 "$log"
fi
rm -f "$log"
exit "$rc"
