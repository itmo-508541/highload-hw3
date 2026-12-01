#!/usr/bin/env bash
# Запуск MapReduce-задачи через Hadoop Streaming.
# Использование (из хоста):
#   docker compose exec namenode bash /lab/run-job.sh with-combiner
#   docker compose exec namenode bash /lab/run-job.sh no-combiner
set -euo pipefail

MODE=${1:?"укажи режим: with-combiner | no-combiner"}
INPUT=/events/events.csv
OUTPUT=/results/$MODE

# TODO: найти jar Hadoop Streaming внутри образа (find /opt/hadoop -name 'hadoop-streaming*.jar').
STREAMING_JAR=TODO

# TODO: удалить старый $OUTPUT — MapReduce падает, если выходной каталог уже существует.

# TODO: собрать аргументы hadoop jar:
#   -files      mapper.py,reducer.py (чтобы они доставились на узлы задачи)
#   -input / -output
#   -mapper / -reducer
#   -combiner   только в режиме with-combiner
#   (опционально) -D mapreduce.job.reduces=N — сколько reducer'ов и почему
# TODO: сохранить вывод задачи в лог, чтобы потом сравнить счётчики:
#   Map output records, Combine input/output records, Reduce input records, свой счётчик битых строк.

# TODO: вывести результат: hdfs dfs -cat "$OUTPUT"/part-*
