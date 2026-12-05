# План выполнения HW3 (рабочий файл, в сдачу не обязателен)

Дедлайн: **12.12.2026, 23:59 МСК**. Сдача: свой публичный репозиторий + PR в
`itmo-ipkn/highload_autumn_2026` (заголовок `[devops] ... 3я работа`, студент и группа,
ссылка на скринкаст ≤ 1 мин).

## Границы использования AI (из задания)

- **Можно с AI** (`TODO` в коде): docker-compose, конфиги Hadoop, генератор данных, шаблон скрипта нагрузки.
- **Только сам** (`TODO(сам)` в коде): размер блока и репликация, ключи ClickHouse
  (PARTITION BY / ORDER BY), политика вытеснения Redis, гипотезы и выводы экспериментов.
- Нужно понимать каждую строку и уметь объяснить исход экспериментов.

Найти все места: `grep -rn "TODO(сам)" .` и `grep -rn "TODO" .`

## Чек-лист

### Часть 1. Hadoop
- [x] Выбрать версию образа apache/hadoop, проверить наличие python3
- [x] `hadoop/conf/*.xml` — заполнить (blocksize/replication — **сам**)
- [x] `compose.yaml` — namenode + 3 datanode + hdfs-data-init, volumes
- [ ] `compose.yaml` — hdfs-init
- [ ] `hadoop/generate_events.py` — генератор ≥ 200 МБ с битыми строками
- [ ] `hadoop/init-hdfs.sh` — ожидание кластера, идемпотентная загрузка
- [ ] Скриншот 1: `hdfs fsck ... -files -blocks -locations`
- [ ] `hadoop/mapper.py`, `hadoop/reducer.py`, `hadoop/run-job.sh`
- [ ] Скриншот 2: счётчики с combiner / без
- [ ] Гипотеза об отказе DataNode в README (**сам, до эксперимента**)
- [ ] Скриншот 3: fsck при остановленном DataNode и после возврата

### Часть 2. ClickHouse
- [ ] Версия образа, volume, порты, init-каталог
- [ ] `01_schema.sql` (ключи — **сам**)
- [ ] `02_users.sql`: профиль, пользователь с sha256, GRANT, квота; пароль default
- [ ] `03_seed.sql`: 10 млн строк с распределениями
- [ ] `queries.sql` + 3 скриншота

### Часть 3. Redis
- [ ] Выбрать сценарий (rate limiter / лидерборд / блокировка)
- [ ] `redis/redis.conf` (политика вытеснения — **сам**)
- [ ] `redis/load.py` — сценарий + проверка корректности + метрики
- [ ] 3 скриншота

### Сдача
- [ ] README: все TODO закрыты, 9 скриншотов
- [ ] `docker compose down -v && docker compose up -d --build` с нуля — всё поднимается
- [ ] Скринкаст ≤ 1 мин, PR
