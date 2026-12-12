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
down:  ## остановить всё
	clear
	rm -f redis/logs/*.csv
	$(COMPOSE) down -v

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

# ---------------------------------------------------------------- скринкаст (SCENARIO)
# Шаг 0: h0, c0, r0 — поднять и показать состояние; шаг 1: c1, h1, r1; шаг 2: h2.
CHD := $(COMPOSE) exec -T clickhouse clickhouse-client   # пользователь default (пароль из env контейнера)

.PHONY: h0 h1 h2 c0 c1 r0 r1

h0:  ## скринкаст: HDFS поднят, events.csv загружен
	@echo '== Hadoop: NameNode, 3 DataNode, загрузка events.csv (hdfs-init) =='
	@$(COMPOSE) up -d --build namenode datanode1 datanode2 datanode3 hdfs-init
	@$(COMPOSE) wait hdfs-init >/dev/null
	@echo; echo '== Живые DataNode =='
	@$(COMPOSE) exec namenode hdfs dfsadmin -report -live 2>/dev/null | grep -E '^(Live datanodes|Hostname:)'
	@echo; echo '== Данные в HDFS =='
	@$(COMPOSE) exec namenode hdfs dfs -ls -h /events 2>/dev/null

h1:  ## скринкаст: блоки и реплики, MapReduce без combiner
	@echo '== /events/events.csv: блоки и реплики =='
	@$(COMPOSE) exec namenode hdfs fsck /events/events.csv -files -blocks 2>/dev/null \
	  | grep -E '^[0-9]+\. |Status:|Total blocks|Average block replication' \
	  | sed -E 's/BP-[^:]+://'
	@echo; echo '== MapReduce без combiner (≈ 20 с) =='
	@$(COMPOSE) exec namenode bash /lab/run-job.sh no-combiner 2>&1 \
	  | sed -n '/===== Итоговые/,$$p' \
	  | grep -E '=====|Map input records|Map output records|Reduce shuffle bytes|Reduce input records|BrokenLines=|^[a-z_]+[[:space:]]+[0-9]'

h2:  ## скринкаст: MapReduce с combiner
	@echo '== MapReduce с combiner (≈ 20 с) =='
	@$(COMPOSE) exec namenode bash /lab/run-job.sh with-combiner 2>&1 \
	  | sed -n '/===== Итоговые/,$$p' \
	  | grep -E '=====|Map output records|Combine input records|Combine output records|Reduce input records|Reduce shuffle bytes|^[a-z_]+[[:space:]]+[0-9]'

c0:  ## скринкаст: ClickHouse поднят
	@echo '== ClickHouse: при первом старте выполняет initdb (схема, пользователи, 10 млн строк) =='
	@$(COMPOSE) up -d clickhouse
	@$(COMPOSE) ps clickhouse

c1:  ## скринкаст: таблица наполнена, топ пользователей по покупкам
	@until [ "$$($(CHD) --query 'SELECT count() FROM hw3.events' 2>/dev/null)" = 10000000 ]; do sleep 2; done
	@echo '== hw3.events: строк в таблице (пользователь analyst_ro) =='
	@$(CH) --query 'SELECT count() AS rows FROM hw3.events'
	@echo; echo '== Топ-10 пользователей по сумме покупок (purchase) =='
	@$(CH) --queries-file /queries/06-ch-top.sql

# Redis в скринкасте — только при ограничении памяти (опыт lowmem из README):
# maxmemory 2 МБ через CONFIG SET (redis.conf не меняется; 128mb вернёт down -v или restart),
# 10 000 клиентов, SCALE копий нагрузки с общим RUN_ID.
MAXMEMORY_LOW ?= 2mb
r0 r1: RUN_ID = lowmem
r0 r1: export CLIENTS = 10000

r0:  ## скринкаст: Redis с maxmemory 2 МБ, нагрузка SCALE копиями, журналы в redis/logs
	@echo '== Redis: maxmemory $(MAXMEMORY_LOW) (CONFIG SET), AOF, политика вытеснения =='
	@$(COMPOSE) up -d redis
	@until $(COMPOSE) exec -T redis redis-cli PING >/dev/null 2>&1; do sleep 0.5; done
	@$(COMPOSE) exec redis redis-cli CONFIG SET maxmemory $(MAXMEMORY_LOW) >/dev/null
	@$(COMPOSE) exec redis redis-cli CONFIG GET appendonly appendfsync maxmemory maxmemory-policy
	@$(COMPOSE) exec redis redis-cli INFO stats | grep -E '^evicted_keys:' | sed 's/^/до нагрузки: /'
	@echo; echo '== Нагрузка: $(SCALE) копии redis-load, $(CLIENTS) клиентов, общий RUN_ID=$(RUN_ID) =='
	@rm -f redis/logs/$(RUN_ID)-*.csv
	@$(COMPOSE) --profile tools up --build --scale redis-load=$(SCALE) redis-load 2>&1 | grep -E 'run=|done:'
	@$(COMPOSE) --profile tools rm -f redis-load >/dev/null 2>&1
	@echo; echo '== Журналы для analyze.py =='
	@ls -lh redis/logs/$(RUN_ID)-*.csv | awk '{print $$5, $$9}'

r1:  ## скринкаст: анализ журналов r0 (analyze.py) и состояние Redis
	@echo '== analyze.py: журналы $(RUN_ID)-*.csv, лимит $(LIMIT) за $(WINDOW_S) с =='
	@python3 redis/analyze.py redis/logs/$(RUN_ID)-*.csv --limit $(LIMIT) --window $(WINDOW_S) || true
	@echo; echo '== Состояние Redis после нагрузки =='
	@$(COMPOSE) exec redis redis-cli INFO memory | grep -E '^(used_memory_human|maxmemory_human|maxmemory_policy):'
	@$(COMPOSE) exec redis redis-cli INFO stats | grep -E '^evicted_keys:' | sed 's/^/после нагрузки: /'
