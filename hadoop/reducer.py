#!/usr/bin/env python3
"""Reducer и combiner для Hadoop Streaming.

Вход (stdin):   строки <type>\t<количество>\t<сумма amount>, ОТСОРТИРОВАННЫЕ по ключу —
                все строки одного type идут подряд.
Выход (stdout): <type>\t<количество>\t<сумма amount> — по одной строке на type.

Вход и выход в одном формате, поэтому этот же файл работает и как combiner:
он может получить и строки mapper'а (количество 1), и уже частично сложенные
строки (количество 1000) — складывает и то и другое одинаково.

Суммы складываются в целых копейках: сумма float на миллионах строк
может разойтись со сводкой генератора на копейки, сумма целых — нет.
"""
import sys


def to_cents(amount: str) -> int:
    """"12.34" -> 1234. Формат amount гарантирует mapper: цифры, точка, две цифры."""
    rubles, kopecks = amount.split(".")
    return int(rubles) * 100 + int(kopecks)


def from_cents(cents: int) -> str:
    """1234 -> "12.34"."""
    return f"{cents // 100}.{cents % 100:02d}"


def emit(key: str, total: int, cents: int) -> None:
    print(f"{key}\t{total}\t{from_cents(cents)}")


def main() -> None:
    current_key = None
    total = 0      # сколько событий у текущего ключа
    cents = 0      # их сумма amount в копейках
    for line in sys.stdin:
        key, n, amount = line.rstrip("\n").split("\t")
        if key != current_key:
            # ключ сменился: группа предыдущего ключа закончилась
            if current_key is not None:
                emit(current_key, total, cents)
            current_key, total, cents = key, 0, 0
        total += int(n)
        cents += to_cents(amount)
    # после цикла осталась последняя группа — её никто не вывел
    if current_key is not None:
        emit(current_key, total, cents)


if __name__ == "__main__":
    main()
