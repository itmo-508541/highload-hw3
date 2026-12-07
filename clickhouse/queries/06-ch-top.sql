-- топ-10 пользователей по сумме amount среди purchase;
SELECT
    user_id,
    sum(amount) AS total_amount,
    count()     AS purchases
FROM hw3.events
WHERE event_type = 'purchase'
GROUP BY user_id
ORDER BY total_amount DESC
LIMIT 10;
