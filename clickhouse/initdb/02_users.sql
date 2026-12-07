-- Профиль
CREATE SETTINGS PROFILE IF NOT EXISTS analyst_profile
    SETTINGS readonly = 1, max_memory_usage = 2000000000, max_execution_time = 30;

-- Пароль хранится как sha256-хеш; сам пароль в README.
CREATE USER IF NOT EXISTS analyst_ro
    IDENTIFIED WITH sha256_hash BY '346a1cd61f8bea02358034922e9b576612e3cd886212f5c3caa5ce0edbdde95c'
    SETTINGS PROFILE 'analyst_profile';

-- Минимально необходимые права: только чтение таблиц базы hw3
GRANT SELECT ON hw3.* TO analyst_ro;

-- Квота: не более 100 запросов за час
CREATE QUOTA IF NOT EXISTS analyst_quota
    FOR INTERVAL 1 hour MAX queries = 100
    TO analyst_ro;
