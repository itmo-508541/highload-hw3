#!/usr/bin/env python3
"""Mapper для Hadoop Streaming.

Вход (stdin): строки CSV event_id,user_id,type,produced_at,amount
Выход (stdout): <type>\t<значение>  — ключ и значение разделены табом.

Что выдавать в значении, чтобы reducer мог посчитать И количество, И сумму amount?
Подумай также, подойдёт ли твой reducer в роли combiner (вход combiner'а = выход mapper'а,
выход combiner'а = вход reducer'а — форматы должны совпадать).
"""
import sys


def parse(line: str):
    """Разобрать строку. Вернуть (type, amount) или None, если строка битая."""
    # TODO: разбить по запятой, проверить число полей
    # TODO: проверить type по списку допустимых
    # TODO: amount — число; подумай про float vs Decimal vs «целые копейки»
    raise NotImplementedError


def main() -> None:
    for line in sys.stdin:
        parsed = parse(line.rstrip("\n"))
        if parsed is None:
            # Пользовательский счётчик в Streaming — специальная строка в STDERR:
            #   reporter:counter:<группа>,<имя счётчика>,<приращение>
            # TODO: увеличить счётчик битых строк
            continue
        # TODO: print(f"{type}\t{...}")


if __name__ == "__main__":
    main()
