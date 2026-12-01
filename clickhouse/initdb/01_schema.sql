-- Выполняется автоматически при ПЕРВОМ старте контейнера (пустой volume).
-- Порядок применения задаётся префиксом имени файла: 01_, 02_, 03_.

-- TODO: отдельная база данных или default? Реши и используй её во всех файлах.
CREATE DATABASE IF NOT EXISTS TODO;

CREATE TABLE IF NOT EXISTS TODO.events
(
    event_time  DateTime,
    event_type  LowCardinality(String),   -- view, click, add_to_cart, purchase, refund
    user_id     UInt64,
    country     LowCardinality(String),
    amount      Decimal(12, 2)
)
ENGINE = MergeTree
-- TODO(сам): PARTITION BY. Чем грозят слишком мелкие партиции (например, по часу)?
PARTITION BY TODO
-- TODO(сам): ORDER BY. Посмотри на три запроса из задания (clickhouse/queries.sql):
--   по каким столбцам они фильтруют и группируют? Порядок столбцов в ключе важен —
--   объясни свой выбор в README.
ORDER BY (TODO);
