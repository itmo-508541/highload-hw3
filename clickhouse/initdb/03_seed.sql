INSERT INTO hw3.events
SELECT
    -- 3 месяца: 2026-09-01 00:00:00 … 2026-11-30 23:59:59 (91 сутки), равномерно.
    toDateTime('2026-09-01 00:00:00') + r_time % (91 * 86400) AS event_time,

    -- Неравные веса (воронка): view 60 %, click 25 %, add_to_cart 8 %, purchase 5 %, refund 2 %.
    multiIf(r_type < 60, 'view',
            r_type < 85, 'click',
            r_type < 93, 'add_to_cart',
            r_type < 98, 'purchase',
                         'refund') AS event_type,

    -- 1..100 000, но не равномерно: квадрат равномерного числа на [0, 1) сдвигает активность
    -- к малым id — у части пользователей событий заметно больше (есть кого выводить в топ-10).
    1 + toUInt64(floor(100000 * pow(r_user / 4294967296, 2))) AS user_id,

    -- Страны с неравными весами: RU 40, KZ 15, BY 12, UZ 10, AM 8, GE 7, RS 8 (%).
    multiIf(r_country < 40, 'RU',
            r_country < 55, 'KZ',
            r_country < 67, 'BY',
            r_country < 77, 'UZ',
            r_country < 85, 'AM',
            r_country < 92, 'GE',
                            'RS') AS country,

    -- 0 для view и click; иначе логнормальное: медиана ≈ e^3.5 ≈ 33, длинный правый хвост.
    -- Сумма переводится в целые копейки и уже потом в Decimal: прямой CAST из Float
    -- отбрасывает дробную часть и теряет копейку примерно у 6 % значений.
    if(event_type IN ('view', 'click'),
       toDecimal64(0, 2),
       toDecimal64(toInt64(round(r_amount * 100)), 2) / 100) AS amount
FROM
(
    SELECT
        rand(1)                 AS r_time,
        rand(2) % 100           AS r_type,
        rand(3)                 AS r_user,
        rand(4) % 100           AS r_country,
        randLogNormal(3.5, 1.0) AS r_amount
    FROM numbers(10000000)
);
