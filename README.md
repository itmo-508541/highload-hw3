# HW3. Большие данные и NoSQL: Hadoop, ClickHouse, Redis

## Запуск

```bash
docker compose up -d --build
```

Одна NameNode, три DataNode. Создание файла `/events/events.csv` происхдит в сервисе `hdfs-init`

```bash
docker compose logs hdfs-init # через 1-2 минуты будет увидеть файл /events/events.csv
docker compose ps             # по завершении работы в списке сервисов hdfs-init уже не будет
```

## Часть 1. Hadoop и MapReduce

### Блоки и реплики

```bash
docker compose exec namenode hdfs fsck /events/events.csv -files -blocks
```

Для хранения файла `/events/events.csv` потребовалось 12 блоков по 16 Mb и ещё 1 блок на 8 Mb.

![HDFS fsck](screenshots/01-fsck-events-csv-files-blocks.png)

Каждый блок имеет три реплики: `Live_repl=3`.

### MapReduce: combiner

Задача считает количество событий каждого типа и сумму `amount` по ним. Написана на Python и запускается через Hadoop Streaming в режиме `local`:

```bash
docker compose exec namenode bash /lab/run-job.sh no-combiner
docker compose exec namenode bash /lab/run-job.sh with-combiner
```

Скрипт удаляет старый каталог результата `/results/<режим>`, запускает задачу, сохраняет полный лог в `/tmp/<режим>.log` внутри контейнера и печатает итоговые счётчики и результат.

**Mapper** ([`hadoop/mapper.py`](hadoop/mapper.py)) читает строки CSV `event_id,user_id,type,produced_at,amount`. Для каждой корректной строки печатает `<type>\t1\t<amount>`: ключ — тип события, значение — количество (1) и сумма. Сумма остаётся строкой, чтобы не терять точность на `float`.

Строка считается битой, если:

- полей не 5 (`BrokenFields`);
- `event_id` или `user_id` не число (`BrokenId`);
- тип не из списка `view, click, add_to_cart, purchase, refund` (`BrokenType`);
- `amount` не вида «цифры, точка, две цифры» (`BrokenAmount`). Так отсекаются и `abc`, и `nan`, `inf`, `-5.00`, которые принял бы `float()`.

Битая строка в результат не попадает. Mapper увеличивает пользовательский счётчик строкой в stderr `reporter:counter:HW3,BrokenLines,1`, а также счётчик её вида в той же группе `HW3`.

**Reducer** ([`hadoop/reducer.py`](hadoop/reducer.py)) получает строки, отсортированные по типу, складывает количество и сумму, пока тип не сменится, и печатает `<type>\t<количество>\t<сумма>`. Суммы складываются в целых копейках. Вход и выход у reducer в одном формате, поэтому тот же файл используется как combiner в режиме `with-combiner`.

Проверка: генератор печатает в лог `hdfs-init` сводку — `broken=4623` (`fields=1539 amount=1512 type=1572`), количество и `sum_amount` по типам. Счётчики `HW3` и результат задачи совпадают с ней до копейки.

| Счётчик | [no-combiner](./screenshots/02-no-combiner.txt) | [with-combiner](./screenshots/03-with-combiner.txt) |
|---|---:|---:|
| Map output records         | 4674499      | 4674499    |
| Combine input records      | —            | 4674499    |
| Combine output records     | —            | 65         |
| Reduce input records       | 4674499      | 65         |
| Битые строки (BrokenLines) | 4623         | 4623       |

`Map output records` не должен зависеть от способа запуска: это результат работы Map, это же количество `Reduce input records` попадает в Reduce без Combiner. С Combiner же на стадию Redude попадает значительно меньше записей, так как предварительно обрабатываются ещё до shuffle. Итоги и количество битых строк в обоих вариантах должно совпадать.

![MapReduce counters](./screenshots/03-with-combiner.png)

### Отказ DataNode

**Гипотеза (записана ДО эксперимента):**

После остановки одного или двух DataNode, при условии, что все блоки имеют реплики на всех нодах, данные останутся доступным для чтения. Операции типа MapReduce возможна. `hdfs fsck` покажет какой-то иной статус, не HEALTHY. До тех пор, пока количество DataNodes не будет равно `dfs.replication`, можно будет только читать файлы.

```bash
docker compose stop datanode1
docker compose exec namenode hdfs dfsadmin -report
docker compose exec namenode hdfs fsck /events/events.csv -files -blocks

docker compose exec namenode bash /lab/run-job.sh no-combiner
docker compose exec namenode bash /lab/run-job.sh with-combiner

docker compose start datanode1
docker compose exec namenode hdfs dfsadmin -report
docker compose exec namenode hdfs fsck /events/events.csv -files -blocks
```

**Что получилось:**

* Записан результат выполнения команд [dfsadmin -report](./screenshots/04-dfsadmin-report.txt) и [fsck /events/events.csv -files -blocks](./screenshots/04-fsck-events-csv-files-blocks.txt).
* После выключения одной DataNode все блоки были доступны для чтения. У NameNode была вся информация обр всех имеющихся блоках, но также было известно, что всего 2 из 3 DataNode имеют реплики этих блоков.
* Статус так и остался HEALTHY.
* Процедура MapReduce сработала без ошибок.

После отключения второй DataNode я сразу же запустил процедуру MapReduce. Процедура завершилась до того, как NameNode узнала о выключенной ноде. Операция завершилась с ошибкой:

```
2026-12-06 17:07:34 ERROR StreamJob:1026 - Job not successful!
Streaming Command Failed!
```

Повторный же запуск с двумя выключенными нодами сработал успешно.

![DataNode failure](./screenshots/04-mapreduce-failed.png)

## Часть 2. ClickHouse

Сервис `clickhouse`, образ `clickhouse/clickhouse-server:26.9.48.3` — фиксированный тег, чтобы повторный запуск «с нуля» дал тот же сервер.

- Данные — в именованном volume `clickhouse-data` (`/var/lib/clickhouse`).
- `clickhouse/initdb` смонтирован в `/docker-entrypoint-initdb.d`. Скрипты выполняются по алфавиту — `01_schema.sql` (база `hw3`, таблица `events`) → `02_users.sql` (профиль, пользователь, права, квота) → `03_seed.sql` (10 млн строк), — и **только при первом старте**, пока в volume нет каталога `data`. Если скрипт упал, контейнер завершится, а следующий старт напишет `Skipping initialization`. Пересоздать базу: `docker compose down -v` (или удалить volume `clickhouse-data`).
- Пароль `default` — переменная `CLICKHOUSE_PASSWORD` в `compose.yml`. Через SQL его не поменять. `CLICKHOUSE_DEFAULT_ACCESS_MANAGEMENT=1` разрешает `default` создавать пользователей, профили и квоты из `02_users.sql`.
- `ulimits nofile` 262144 — по рекомендации документации образа.

Проверка загрузки (клиент внутри контейнера берёт пароль `default` из `CLICKHOUSE_PASSWORD`):

```
covex@Dell-Covex:~/Yandex.Practicum/ipkn/highload-HW3$ docker compose logs clickhouse | grep -E 'running|Skipping'
clickhouse-1  | /entrypoint.sh: running /docker-entrypoint-initdb.d/01_schema.sql
clickhouse-1  | /entrypoint.sh: running /docker-entrypoint-initdb.d/02_users.sql
clickhouse-1  | /entrypoint.sh: running /docker-entrypoint-initdb.d/03_seed.sql
covex@Dell-Covex:~/Yandex.Practicum/ipkn/highload-HW3$ docker compose exec clickhouse clickhouse-client -q "SELECT count(), min(event_time), max(event_time), uniqExact(user_id) FROM hw3.events" --format PrettyCompactMonoBlock
   ┌──count()─┬─────min(event_time)─┬─────max(event_time)─┬─uniqExact(user_id)─┐
1. │ 10000000 │ 2026-09-01 00:00:01 │ 2026-11-30 23:59:59 │             100000 │
   └──────────┴─────────────────────┴─────────────────────┴────────────────────┘
```

### Пользователи и квота

```
covex@Dell-Covex:~/Yandex.Practicum/ipkn/highload-HW3$ docker compose exec clickhouse clickhouse-client -q "SHOW CREATE SETTINGS PROFILE analyst_profile"
CREATE SETTINGS PROFILE `analyst_profile` SETTINGS readonly = 1, max_memory_usage = 2000000000, max_execution_time = 30.
covex@Dell-Covex:~/Yandex.Practicum/ipkn/highload-HW3$ docker compose exec clickhouse clickhouse-client -q "SHOW CREATE QUOTA analyst_quota"
CREATE QUOTA analyst_quota FOR INTERVAL 1 hour MAX queries = 100 TO analyst_ro
covex@Dell-Covex:~/Yandex.Practicum/ipkn/highload-HW3$ docker compose exec clickhouse clickhouse-client -q "SHOW GRANTS FOR analyst_ro"
GRANT SELECT ON hw3.* TO analyst_ro
covex@Dell-Covex:~/Yandex.Practicum/ipkn/highload-HW3$ docker compose exec clickhouse clickhouse-client -q "SELECT quota_name, start_time, end_time, queries, max_queries FROM system.quotas_usage WHERE quota_name = 'analyst_quota'"
analyst_quota	2026-12-07 07:00:00	2026-12-07 08:00:00	6	100
```

### Запросы

1. События по типу и часу

Текст запроса: [05-ch-hour.sql](./clickhouse/queries/05-ch-hour.sql)

Запуск:

```bash
docker compose exec clickhouse clickhouse-client --user analyst_ro --password 'Lvz7dt5TbwVXxmFV' --queries-file /queries/05-ch-hour.sql --format PrettyCompactMonoBlock
```

Скриншот:

![ClickHouse by hour](screenshots/05-ch-hour.png)

2. Топ-10 пользователей по сумме purchase

Текст запроса: [06-ch-top.sql](./clickhouse/queries/06-ch-top.sql)

Запуск:

```bash
docker compose exec clickhouse clickhouse-client --user analyst_ro --password 'Lvz7dt5TbwVXxmFV' --queries-file /queries/06-ch-top.sql --format PrettyCompactMonoBlock
```

Скриншот:

![ClickHouse top users](screenshots/06-ch-top.png)

3. Квантили amount по странам

Текст запроса: [07-ch-quantiles.sql](./clickhouse/queries/07-ch-quantiles.sql)

Запуск:

```bash
docker compose exec clickhouse clickhouse-client --user analyst_ro --password 'Lvz7dt5TbwVXxmFV' --queries-file /queries/07-ch-quantiles.sql --format PrettyCompactMonoBlock
```

Скриншот:

![ClickHouse quantiles](screenshots/07-ch-quantiles.png)

## Часть 3. Redis

### Конфигурация

Политика вытеснения задана как `maxmemory-policy volatile-lru`: вытесняются ключи с TTL, к которым дольше всех не обращались (`volatile-*` работает как `noeviction`, если не задан TTL). Такая политика выбрана чтобы ограничивать тех, кто пришёл только что, вместо того, чтобы ограничивать тех, кто больше никогда не придёт.

### Сценарий: ограничитель частоты запросов (rate limiter) на INCR + EXPIRE

Каждый запрос клиента - это один вызов скрипта Lua `INCR` + `EXPIRE`: 

- если возвращаемое значение `INCR rt:<RUN_ID>:<клиент>` равно 1 , то устанавливается `EXPIRE` на `WINDOW_S=5` секунд
- запрос разрешён, если значение не больше `LIMIT=300`
- окно начинается с первого запроса клиента и заканчивается, когда истекает ключ

Скрипт выполняется атомарно, поэтому параллельные запросы получают разные значения счётчика, а ключ не остаётся без срока, даже если клиент упадёт. [`load.py`](redis/load.py) запускает `WORKERS=16` потоков, каждый запрос — от случайного из `CLIENTS=100` клиентов, и пишет журнал в `redis/logs/`.

[`analyze.py`](redis/analyze.py) на хосте считает пропускную способность и p50/p95/p99 по всем замерам. Он проверяет каждое окно: значения счётчика идут 1…M без пропусков и повторов, разрешено ровно min(M, `LIMIT`), у ключей есть TTL.

Ограничения: на стыке двух окон может пройти до `LIMIT*2` за короткий интервал. Нагрузка замкнутая (поток ждёт ответа), поэтому хвост латентности занижен, а скорость одной копии упирается в Python, а не в Redis. Копии, запущенные через `--scale`, делят лимит с общим `RUN_ID`. Ошибки Redis считаются отдельно и в перцентили не входят.


**Запуск с параметрами по умолчанию (RUN_ID=r1, LIMIT=300, CLIENTS=100, 200 000 операций):**

```bash
rm -f redis/logs/*.csv
docker compose down -v --rmi local
docker compose up -d redis
docker compose run --rm redis-load
python3 redis/analyze.py redis/logs/r1-*.csv --limit 300 --window 5
```

![Redis config](screenshots/08-redis-r1.png)

**Уменьшенный лимит в 5 секунд с 300 до 50 операций:**

```bash
RUN_ID=limit50 LIMIT=50 docker compose run --rm redis-load
python3 redis/analyze.py redis/logs/limit50-*.csv --limit 50 --window 5
```

![Redis config](screenshots/09-redis-limit50.png)

**Ограничение в 2 мегабайта памяти для Redis и 10 000 клиентов:**

```bash
docker compose down -v --rmi local
docker compose up -d redis
docker compose exec redis redis-cli CONFIG SET maxmemory 2mb
RUN_ID=lowmem CLIENTS=10000 docker compose run --rm redis-load
python3 redis/analyze.py redis/logs/lowmem-*.csv --limit 300 --window 5
docker compose exec redis redis-cli INFO memory | grep -E '^(used_memory_human|maxmemory_human|maxmemory_policy):'
docker compose exec redis redis-cli INFO stats | grep evicted_keys
docker compose exec redis redis-cli INFO errorstats
#docker compose exec redis redis-cli CONFIG SET maxmemory 128mb
```

![Redis config](screenshots/10-redis-lowmem.png)

Ограничения по памяти нужно подбирать под конкретный профиль нагрузки: количество требуемой памяти зависит от того, сколько разных клиентов сделало запрос в последние 5 секунд.

```bash
docker compose down -v --rmi local
docker compose up -d redis
docker compose exec redis redis-cli CONFIG SET maxmemory 2mb
docker compose exec redis redis-cli INFO memory | grep -E '^(used_memory|maxmemory|evicted_keys):'
# used_memory:1393080
# maxmemory:2097152
#
# свободная память - 2097152-1393080=704072
python3 -c 'for i in range(10000): print("INCR rt:test:c%d\r\nEXPIRE rt:test:c%d 60\r" % (i, i))' | docker compose exec -T redis redis-cli --pipe
# All data transferred. Waiting for the last reply...
# Last reply received from server.
# errors: 0, replies: 20000
#
# все запросы прошли без ошибок!
docker compose exec redis redis-cli INFO memory | grep -E '^(used_memory|maxmemory):'
# used_memory:2097272
# maxmemory:2097152
docker compose exec redis redis-cli INFO stats | grep -E 'evicted_keys|expired_keys'
# expired_keys:0
# expired_keys_active:0
# evicted_keys:762
```

Значит на один ключ требуется `(2097272 - 1393080) / (10000 - 762)`, примерно 77 байт:

- с доступной памятью в `704072` байт этой памяти хватит только для `704072 / 77`, примерно для 9143 клиента
- для дефолтного профиля `r1` со 100 клиентами памяти хватит всегда
- 128Mb хватит для `128 * 1024 * 1024 / 77`, примерно для 1743087 клиентов

При исчерпании памяти, клиенты с вытесненными ключами будут считаться "новыми".
