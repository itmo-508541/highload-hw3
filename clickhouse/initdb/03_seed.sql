-- Наполнение events: не менее 10 000 000 строк одним INSERT ... SELECT ... FROM numbers(...).

INSERT INTO TODO.events
SELECT
    -- TODO: event_time — равномерно (или как решишь) на интервале 3 месяца.
    --       Подсказка: начальная дата + rand() % <секунд в 3 месяцах>.
    TODO AS event_time,

    -- TODO: event_type — НЕравномерные веса через rand().
    --       Подсказка: взять r = rand() % 100 и разложить по диапазонам через multiIf.
    --       Важно: если вызвать rand() несколько раз в одной строке, получишь РАЗНЫЕ числа —
    --       как сделать, чтобы тип и amount опирались на одно и то же значение?
    TODO AS event_type,

    -- TODO: user_id в диапазоне 1..100 000
    TODO AS user_id,

    -- TODO: country — несколько стран (тоже можно с неравными весами)
    TODO AS country,

    -- TODO: amount — 0 для view и click, иначе логнормальное/иное неравномерное.
    --       Посмотри функции randLogNormal / randExponential в документации ClickHouse
    --       и приведение к Decimal(12, 2).
    TODO AS amount
FROM numbers(10000000);

-- TODO: проверка после загрузки (выполни руками и сделай скриншот):
--   SELECT count(), min(event_time), max(event_time), uniqExact(user_id) FROM TODO.events;
--   SELECT event_type, count() FROM TODO.events GROUP BY event_type;  -- веса правда неравные?
