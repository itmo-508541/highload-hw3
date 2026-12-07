CREATE DATABASE IF NOT EXISTS hw3;

CREATE TABLE IF NOT EXISTS hw3.events
(
    event_time  DateTime,
    event_type  LowCardinality(String),   -- view, click, add_to_cart, purchase, refund
    user_id     UInt64,
    country     LowCardinality(String),
    amount      Decimal(12, 2)
)
ENGINE = MergeTree
PARTITION BY toYYYYMM(event_time)
ORDER BY (event_type,event_time,user_id);
