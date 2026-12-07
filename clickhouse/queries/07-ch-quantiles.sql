-- quantiles(0.5, 0.9, 0.99)(amount) по странам.
SELECT
    country,
    count() AS events_with_amount,
    quantiles(0.5, 0.9, 0.99)(amount) AS q50_q90_q99
FROM hw3.events
WHERE amount > 0
GROUP BY country
ORDER BY country;
