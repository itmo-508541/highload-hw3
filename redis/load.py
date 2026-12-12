#!/usr/bin/env python3
"""Нагрузка на ограничитель частоты (rate limiter) на Redis: INCR + EXPIRE в скрипте Lua.

Ограничение: не больше LIMIT запросов клиента за окно WINDOW_S секунд.
Окно начинается с первого запроса клиента (ключ без номера окна, TTL и есть окно).

Скрипт только создаёт нагрузку и пишет журнал: одна строка CSV на операцию,
файл /logs/<RUN_ID>-<имя контейнера>.csv. Перцентили и проверку корректности
считает analyze.py на хосте по всем файлам прогона — так можно запускать
несколько копий (docker compose ... --scale redis-load=N) с общими клиентами.
"""
import csv
import os
import random
import socket
import sys
import threading
import time
from concurrent.futures import ThreadPoolExecutor

import redis


def env_int(name: str, default: int) -> int:
    """Целое из переменной окружения; пустая строка (так её передаёт compose) = умолчание."""
    return int(os.getenv(name) or default)


REDIS_HOST = os.getenv("REDIS_HOST") or "localhost"
REDIS_PORT = env_int("REDIS_PORT", 6379)
TOTAL_OPS = env_int("TOTAL_OPS", 10000)  # операций в этом процессе
WORKERS = env_int("WORKERS", 16)         # потоков в этом процессе
LIMIT = env_int("LIMIT", 100)            # N: запросов клиента за окно
WINDOW_S = env_int("WINDOW_S", 5)        # окно, секунды
CLIENTS = env_int("CLIENTS", 20)         # K: число клиентов
# Префикс прогона: один на все копии одного запуска, разный у разных запусков.
RUN_ID = os.getenv("RUN_ID") or time.strftime("%Y%m%d-%H%M%S")
LOG_DIR = os.getenv("LOG_DIR", "/logs")

# INCR и EXPIRE выполняются атомарно: пока идёт скрипт, Redis не выполняет
# чужих команд. EXPIRE — только для первого запроса окна (c == 1), иначе
# каждый запрос продлевал бы окно. PTTL нужен analyze.py: по нему видно,
# какому окну принадлежит запрос, и что у ключа есть срок.
LIMITER_LUA = """
local c = redis.call('INCR', KEYS[1])
if c == 1 then
  redis.call('EXPIRE', KEYS[1], ARGV[1])
end
return {c, redis.call('PTTL', KEYS[1])}
"""


def wait_for_redis(r: redis.Redis, timeout_s: int = 30) -> None:
    """Дождаться, пока Redis начнёт отвечать на PING."""
    deadline = time.monotonic() + timeout_s
    while True:
        try:
            r.ping()
            return
        except redis.exceptions.ConnectionError:
            if time.monotonic() > deadline:
                raise
            time.sleep(0.5)


def worker(limiter, n_ops: int, rows: list, lock: threading.Lock) -> None:
    """Выполнить n_ops запросов от случайных клиентов, дописать строки журнала."""
    local = []
    for _ in range(n_ops):
        client = f"c{random.randrange(CLIENTS)}"
        key = f"rt:{RUN_ID}:{client}"
        start_ns = time.time_ns()          # настенные часы: общие для всех контейнеров хоста
        t0 = time.perf_counter_ns()        # монотонные: для латентности
        try:
            counter, pttl = limiter(keys=[key], args=[WINDOW_S])
            result = "allowed" if counter <= LIMIT else "rejected"
            error = ""
        except redis.exceptions.RedisError as e:
            counter, pttl, result, error = "", "", "error", type(e).__name__
        latency_us = (time.perf_counter_ns() - t0) // 1000
        local.append((start_ns, latency_us, client, counter, pttl, result, error))
    with lock:
        rows.extend(local)


def main() -> None:
    r = redis.Redis(host=REDIS_HOST, port=REDIS_PORT, decode_responses=True)
    wait_for_redis(r)
    limiter = r.register_script(LIMITER_LUA)  # EVALSHA, при NOSCRIPT — загрузит заново

    host = socket.gethostname()
    print(f"run={RUN_ID} host={host} ops={TOTAL_OPS} workers={WORKERS} "
          f"limit={LIMIT}/{WINDOW_S}s clients={CLIENTS}")
    print(f"maxmemory-policy={r.config_get('maxmemory-policy')['maxmemory-policy']} "
          f"aof_enabled={r.info('persistence')['aof_enabled']}")

    rows: list = []
    lock = threading.Lock()
    per_worker = [TOTAL_OPS // WORKERS + (1 if i < TOTAL_OPS % WORKERS else 0)
                  for i in range(WORKERS)]
    start = time.perf_counter()
    with ThreadPoolExecutor(max_workers=WORKERS) as pool:
        for f in [pool.submit(worker, limiter, n, rows, lock) for n in per_worker]:
            f.result()
    elapsed = time.perf_counter() - start

    os.makedirs(LOG_DIR, exist_ok=True)
    path = os.path.join(LOG_DIR, f"{RUN_ID}-{host}.csv")
    with open(path, "w", newline="") as f:
        w = csv.writer(f)
        w.writerow(["start_ns", "latency_us", "client", "counter", "pttl_ms", "result", "error"])
        w.writerows(sorted(rows))
    os.chmod(path, 0o644)

    errors = sum(1 for row in rows if row[5] == "error")
    print(f"done: {len(rows)} ops in {elapsed:.2f} s = {len(rows) / elapsed:.0f} ops/s, "
          f"errors={errors}, log={path}")
    print(f"report: python3 redis/analyze.py redis/logs/{RUN_ID}-*.csv --limit {LIMIT} --window {WINDOW_S}")


if __name__ == "__main__":
    try:
        main()
    except redis.exceptions.ConnectionError as e:
        sys.exit(f"Redis недоступен: {e}")
