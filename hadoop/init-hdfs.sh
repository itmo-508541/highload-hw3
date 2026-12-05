#!/usr/bin/env bash
# Одноразовый init-сервис для HDFS (запускается сервисом hdfs-init в compose.yaml).
# Должен быть идемпотентным: повторный `docker compose up` не должен ломаться
# и не должен заново генерировать/заливать файл.
set -euo pipefail

HDFS_DIR=/events
HDFS_FILE=$HDFS_DIR/events.csv
LOCAL_FILE=/tmp/events.csv
MIN_SIZE_MB=200

# 1. Дождаться, пока кластер будет готов.
hdfs dfsadmin -safemode wait
hdfs dfs -mkdir -p "$HDFS_DIR"

# 2. Если файл уже лежит в HDFS — ничего не делать.
if ! hdfs dfs -test -e "$HDFS_FILE"; then
    # 3. Сгенерировать файл.
    python3 /lab/generate_events.py --out "$LOCAL_FILE" --min-size-mb "$MIN_SIZE_MB"

    # 4. Загрузить в HDFS.
    hdfs dfs -put -f "$LOCAL_FILE" "$HDFS_FILE.tmp"
    hdfs dfs -mv "$HDFS_FILE.tmp" "$HDFS_FILE"
fi

# 5. Показать результат в логах.
hdfs dfs -ls -h "$HDFS_DIR"
