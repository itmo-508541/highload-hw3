-- число событий по event_type и toStartOfHour(event_time); 
SELECT
    toStartOfHour(event_time) AS hour,
    event_type,
    count() AS events
FROM hw3.events
GROUP BY hour, event_type
ORDER BY hour, event_type;
