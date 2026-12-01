#!/usr/bin/env python3
"""Reducer (и, возможно, combiner) для Hadoop Streaming.

Вход (stdin): строки <type>\t<значение>, ОТСОРТИРОВАННЫЕ по ключу —
то есть все строки одного type идут подряд.
Выход (stdout): <type>\t<количество>\t<сумма amount>   (формат выбери сам)

Если используешь этот же файл как combiner, его вывод должен иметь
тот же формат, что и вывод mapper'а.
"""
import sys


def main() -> None:
    current_key = None
    # TODO: аккумуляторы для количества и суммы
    for line in sys.stdin:
        key, value = line.rstrip("\n").split("\t", 1)
        # TODO: если key сменился — вывести итог по предыдущему ключу и сбросить аккумуляторы
        # TODO: добавить value к аккумуляторам
    # TODO: не забыть вывести итог по ПОСЛЕДНЕМУ ключу


if __name__ == "__main__":
    main()
