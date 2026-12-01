-- Запросы из задания. Выполнять от имени analyst_ro (заодно проверишь его права):
--   docker compose exec clickhouse clickhouse-client --user analyst_ro --password '...' --queries-file /path
-- Скриншоты результатов — в README.

-- 1. Число событий по event_type и toStartOfHour(event_time)
-- TODO

-- 2. Топ-10 пользователей по сумме amount среди purchase
-- TODO

-- 3. quantiles(0.5, 0.9, 0.99)(amount) по странам
-- TODO: подумай, нужно ли учитывать строки с amount = 0 (view/click) и как это меняет медиану.
