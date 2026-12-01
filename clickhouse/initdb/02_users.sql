-- Пользователь только для чтения с ограничениями и квотой.

-- TODO: профиль настроек: readonly = 1, max_memory_usage = 2 GB (в байтах!), max_execution_time = 30
CREATE SETTINGS PROFILE IF NOT EXISTS TODO SETTINGS TODO;

-- TODO: пароль хранится как sha256-хеш, а не открытым текстом.
--   Получить хеш:  echo -n 'мой_пароль' | sha256sum
--   Синтаксис:     IDENTIFIED WITH sha256_hash BY '<hex>'
--   Сам пароль в репозиторий не клади (только в README «для проверяющего» или в .env.example).
CREATE USER IF NOT EXISTS analyst_ro IDENTIFIED WITH sha256_hash BY 'TODO' SETTINGS PROFILE 'TODO';

-- TODO: какие права нужны аналитику? Минимально необходимые (GRANT SELECT ON ...).

-- TODO: квота — не более 100 запросов в час для analyst_ro.
--   Ищи в документации: CREATE QUOTA ... FOR INTERVAL ... MAX queries = ... TO ...

-- Пароль пользователя default: см. TODO в compose.yaml (сервис clickhouse).
