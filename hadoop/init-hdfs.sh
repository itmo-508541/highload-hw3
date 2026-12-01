#!/usr/bin/env bash
# Одноразовый init-сервис для HDFS (запускается сервисом hdfs-init в compose.yaml).
# Должен быть идемпотентным: повторный `docker compose up` не должен ломаться
# и не должен заново генерировать/заливать файл.
set -euo pipefail

HDFS_DIR=/events            # TODO: каталог в HDFS
HDFS_FILE=$HDFS_DIR/events.csv
LOCAL_FILE=/tmp/events.csv
MIN_SIZE_MB=200

# 1. Дождаться, пока кластер будет готов.
# TODO: цикл ожидания, пока `hdfs dfsadmin -report` не покажет 3 живых DataNode.
# TODO: дождаться выхода NameNode из safemode (подсказка: hdfs dfsadmin -safemode ...).

# 2. Если файл уже лежит в HDFS — ничего не делать.
# TODO: проверка существования (hdfs dfs -test ...) и выход с кодом 0.

# 3. Сгенерировать файл.
# TODO: python3 /lab/generate_events.py --out "$LOCAL_FILE" --min-size-mb "$MIN_SIZE_MB"

# 4. Загрузить в HDFS.
# TODO: hdfs dfs -mkdir -p ...
# TODO: hdfs dfs -put ...
#       Подумай: что увидит MapReduce-задача, если запустить её во время -put?
#       Как сделать загрузку «атомарной» (подсказка: put во временное имя + mv)?

# 5. Показать результат в логах.
# TODO: hdfs dfs -ls -h "$HDFS_DIR"
