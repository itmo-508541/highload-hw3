# HW3. Большие данные и NoSQL: Hadoop, ClickHouse, Redis

<!-- TODO: студент, группа, трек [devops]; ссылка на скринкаст (≤ 1 мин) -->

## Запуск

```bash
docker compose up -d --build
docker compose logs -f hdfs-init      # дождаться загрузки файла в HDFS
```

<!-- TODO: требования к ресурсам (RAM/диск), сколько ждать инициализации,
     как сбросить всё в ноль (docker compose down -v) -->

## Часть 1. Hadoop и MapReduce

### Кластер и параметры HDFS

<!-- TODO(сам): почему выбран именно такой dfs.blocksize и dfs.replication.
     Расчёт: размер файла / размер блока = ожидаемое число блоков. -->

### Блоки и реплики

```bash
docker compose exec namenode hdfs fsck /events/events.csv -files -blocks -locations
```

<!-- TODO: совпало ли число блоков с расчётом? на каких DataNode лежат реплики? -->

![HDFS fsck](screenshots/TODO-hdfs-fsck.png)

### MapReduce: combiner

<!-- TODO: как устроены mapper/reducer, что считается битой строкой, имя счётчика -->

| Счётчик                | Без combiner | С combiner |
|------------------------|-------------:|-----------:|
| Map output records     | TODO         | TODO       |
| Combine input records  | —            | TODO       |
| Combine output records | —            | TODO       |
| Reduce input records   | TODO         | TODO       |
| Битые строки (Counter) | TODO         | TODO       |

<!-- TODO(сам): объяснить разницу. Почему Map output records одинаковый, а Reduce input — нет?
     Почему результат задачи от combiner не меняется? -->

![MapReduce counters](screenshots/TODO-mr-combiner.png)

### Отказ DataNode

**Гипотеза (записана ДО эксперимента):**
<!-- TODO(сам): что покажет fsck, будет ли читаться файл, отработает ли задача,
     что произойдёт после возвращения узла -->

```bash
# TODO: последовательность команд эксперимента
```

**Что получилось:**
<!-- TODO(сам): факты из fsck (under-replicated blocks и т.п.) до/во время/после -->

**Вывод:**
<!-- TODO(сам): подтвердилась ли гипотеза и почему эксперимент закончился именно так -->

![DataNode failure](screenshots/TODO-hdfs-failure.png)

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
