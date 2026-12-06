#!/usr/bin/env python3
"""Mapper для Hadoop Streaming: количество событий и сумма amount по типу.

Вход (stdin):   строки CSV event_id,user_id,type,produced_at,amount
Выход (stdout): <type>\t<количество>\t<сумма amount>, для одной строки — <type>\t1\t<amount>

Формат выхода совпадает с форматом выхода reducer.py, поэтому reducer.py
годится и в роли combiner (вход combiner'а = выход mapper'а,
выход combiner'а = вход reducer'а).

Битая строка не печатается в stdout, а увеличивает счётчики в stderr:
  HW3,BrokenLines  — всего битых строк;
  HW3,Broken<вид>  — по видам: Fields, Id, Type, Amount.
Сумму генератор печатает в сводке как sum_amount, количество битых — как broken и by_broken.
"""
import re
import sys

EVENT_TYPES = {"view", "click", "add_to_cart", "purchase", "refund"}

# Сумма — только цифры, точка и ровно две цифры после неё: "0.00", "20.50".
# Отсекает "abc", "-5.00", "1e3", "nan", "inf" — float() принял бы последние три.
AMOUNT_RE = re.compile(r"\d+\.\d{2}")


def parse(line: str):
    """Разобрать строку. Вернуть (type, amount) или (None, вид поломки)."""
    fields = line.split(",")
    if len(fields) != 5:
        return None, "Fields"
    event_id, user_id, event_type, _produced_at, amount = fields
    if not (event_id.isdigit() and user_id.isdigit()):
        return None, "Id"
    if event_type not in EVENT_TYPES:
        return None, "Type"
    if not AMOUNT_RE.fullmatch(amount):
        return None, "Amount"
    # amount остаётся строкой: reducer сложит её точно, в копейках, без float
    return event_type, amount


def count(name: str) -> None:
    """Увеличить пользовательский счётчик Hadoop Streaming на 1."""
    print(f"reporter:counter:HW3,{name},1", file=sys.stderr)


def main() -> None:
    for line in sys.stdin:
        event_type, value = parse(line.rstrip("\n"))
        if event_type is None:
            count("BrokenLines")
            count("Broken" + value)
            continue
        print(f"{event_type}\t1\t{value}")


if __name__ == "__main__":
    main()
