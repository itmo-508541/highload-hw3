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

<!-- TODO: версия образа, volume, порядок init-скриптов -->

### Схема

<!-- TODO(сам): обоснование PARTITION BY и ORDER BY применительно к запросам ниже -->

### Пользователи и квота

<!-- TODO: что ограничено у analyst_ro, как проверить квоту (SHOW CREATE QUOTA, system.quotas_usage) -->

### Данные

<!-- TODO: как сгенерированы 10 млн строк, какие распределения и почему -->

### Запросы

1. События по типу и часу

   ![ClickHouse by hour](screenshots/TODO-ch-hour.png)

2. Топ-10 пользователей по сумме purchase

   ![ClickHouse top users](screenshots/TODO-ch-top.png)

3. Квантили amount по странам

   ![ClickHouse quantiles](screenshots/TODO-ch-quantiles.png)

<!-- TODO(сам): что видно в результатах (например, почему медиана такая) -->

## Часть 3. Redis

### Конфигурация

<!-- TODO: AOF + appendfsync, maxmemory -->

<!-- TODO(сам): почему выбрана именно эта maxmemory-policy для твоего сценария,
     что произойдёт при исчерпании памяти -->

### Сценарий: TODO

<!-- TODO: какой сценарий выбран, как устроен, какие гарантии/ограничения -->

```bash
docker compose run --rm redis-load
```

![Redis config](screenshots/TODO-redis-config.png)
![Redis load](screenshots/TODO-redis-load.png)
![Redis state](screenshots/TODO-redis-state.png)

<!-- TODO(сам): выводы по результатам нагрузки -->
