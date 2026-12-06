#!/usr/bin/env bash
# Запуск MapReduce-задачи через Hadoop Streaming.
# Использование (из хоста):
#   docker compose exec namenode bash /lab/run-job.sh with-combiner
#   docker compose exec namenode bash /lab/run-job.sh no-combiner
# Полный лог задачи остаётся в контейнере: /tmp/<режим>.log
set -euo pipefail

MODE=${1:?"укажи режим: with-combiner | no-combiner"}
case "$MODE" in
    with-combiner|no-combiner) ;;
    *) echo "неизвестный режим: $MODE (нужен with-combiner или no-combiner)" >&2; exit 2 ;;
esac

INPUT=/events/events.csv
OUTPUT=/results/$MODE
LOG=/tmp/$MODE.log
STREAMING_JAR=$(find /opt/hadoop/share/hadoop/tools/lib -name 'hadoop-streaming-*.jar' -print -quit)

# Один reducer: ключей всего пять, результат — один файл part-00000.
# -files кладёт скрипты в рабочий каталог каждой задачи, поэтому дальше они по имени.
ARGS=(
    -D mapreduce.job.reduces=1
    -files /lab/mapper.py,/lab/reducer.py
    -input "$INPUT"
    -output "$OUTPUT"
    -mapper 'python3 mapper.py'
    -reducer 'python3 reducer.py'
)
# reducer.py годится и как combiner: формат входа и выхода у него один.
if [ "$MODE" = "with-combiner" ]; then
    ARGS+=(-combiner 'python3 reducer.py')
fi

# MapReduce не стартует, если выходной каталог уже существует.
hdfs dfs -rm -r -f "$OUTPUT"

# Лог и счётчики hadoop jar пишет в stderr; tee сохраняет их в файл и показывает на экране.
# При pipefail падение задачи роняет и скрипт.
hadoop jar "$STREAMING_JAR" "${ARGS[@]}" 2>&1 | tee "$LOG"

# Итоговые счётчики работы (блок после «completed successfully») — для таблицы в README.
echo
echo "===== Итоговые счётчики ($MODE) ====="
sed -n '/completed successfully/,/Output directory/p' "$LOG"

echo
echo "===== Результат: type  количество  сумма amount ====="
hdfs dfs -cat "$OUTPUT"/part-*
