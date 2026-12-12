# Команды HW3 для скринкаста и проверки. Список: make help
# Параметры Redis можно переопределить: make redis-load RUN_ID=r2 LIMIT=100

COMPOSE := docker compose
CH      := $(COMPOSE) exec clickhouse clickhouse-client --user analyst_ro --password 'Lvz7dt5TbwVXxmFV' --format PrettyCompactMonoBlock
RUN_ID  ?= r1
LIMIT   ?= 300
WINDOW_S ?= 5
SCALE   ?= 3
export RUN_ID LIMIT WINDOW_S

.PHONY: help up ps down hdfs-init-logs fsck report mr-no-combiner mr-with-combiner \
        dn1-stop dn1-start ch-hour ch-top ch-quantiles redis-config redis-load \
        redis-load-scale redis-report redis-state

help:  ## этот список
	@grep -E '^[a-z0-9-]+:.*## ' $(MAKEFILE_LIST) | awk -F':.*## ' '{printf "  %-18s %s\n", $$1, $$2}'

# ---------------------------------------------------------------- общее
up:  ## поднять всё (HDFS, ClickHouse, Redis)
	$(COMPOSE) up -d --build
ps:  ## состояние сервисов
	$(COMPOSE) ps -a
down:  ## остановить всё (данные в volumes остаются)
	$(COMPOSE) down

# ---------------------------------------------------------------- Hadoop
hdfs-init-logs:  ## лог загрузки events.csv в HDFS
	$(COMPOSE) logs hdfs-init
fsck:  ## блоки и реплики /events/events.csv
	$(COMPOSE) exec namenode hdfs fsck /events/events.csv -files -blocks
report:  ## живые и мёртвые DataNode
	$(COMPOSE) exec namenode hdfs dfsadmin -report
mr-no-combiner:  ## MapReduce без combiner
	$(COMPOSE) exec namenode bash /lab/run-job.sh no-combiner
mr-with-combiner:  ## MapReduce с combiner
	$(COMPOSE) exec namenode bash /lab/run-job.sh with-combiner
dn1-stop:  ## отказ: остановить datanode1
	$(COMPOSE) stop datanode1
dn1-start:  ## вернуть datanode1
	$(COMPOSE) start datanode1

# ---------------------------------------------------------------- ClickHouse
ch-hour:  ## запрос 1: события по типу и часу
	$(CH) --queries-file /queries/05-ch-hour.sql
ch-top:  ## запрос 2: топ-10 по purchase
	$(CH) --queries-file /queries/06-ch-top.sql
ch-quantiles:  ## запрос 3: квантили по странам
	$(CH) --queries-file /queries/07-ch-quantiles.sql

# ---------------------------------------------------------------- Redis
redis-config:  ## настройки персистентности и памяти
	$(COMPOSE) exec redis redis-cli CONFIG GET appendonly appendfsync save maxmemory maxmemory-policy
	$(COMPOSE) exec redis redis-cli INFO persistence | grep -E '^(aof_enabled|aof_last_write_status|aof_current_size)'
redis-load:  ## нагрузка одной копией (RUN_ID=r1 по умолчанию)
	rm -f redis/logs/$(RUN_ID)-*.csv
	$(COMPOSE) run --rm --build redis-load
redis-load-scale:  ## нагрузка SCALE копиями с общим RUN_ID
	rm -f redis/logs/$(RUN_ID)-*.csv
	$(COMPOSE) --profile tools up --build --scale redis-load=$(SCALE) redis-load
	$(COMPOSE) --profile tools rm -f redis-load
redis-report:  ## отчёт: перцентили и проверка корректности
	python3 redis/analyze.py redis/logs/$(RUN_ID)-*.csv --limit $(LIMIT) --window $(WINDOW_S)
redis-state:  ## память, вытеснения, ключи после прогона
	$(COMPOSE) exec redis redis-cli INFO memory | grep -E '^(used_memory_human|maxmemory_human|maxmemory_policy):'
	$(COMPOSE) exec redis redis-cli INFO stats | grep -E '^(evicted_keys|expired_keys):'
	$(COMPOSE) exec redis redis-cli INFO keyspace
