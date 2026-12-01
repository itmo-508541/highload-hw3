#!/usr/bin/env python3
"""Генератор CSV-файла событий для HDFS.

Поля: event_id, user_id, type, produced_at, amount
Размер: не меньше --min-size-mb (по заданию от 200 МБ).
Часть строк намеренно «битые» — чтобы MapReduce-задача пропускала их и считала в Counter.
"""
import argparse

EVENT_TYPES = ["view", "click", "add_to_cart", "purchase", "refund"]


def parse_args() -> argparse.Namespace:
    p = argparse.ArgumentParser()
    p.add_argument("--out", required=True, help="путь к выходному CSV")
    p.add_argument("--min-size-mb", type=int, default=200)
    p.add_argument("--seed", type=int, default=42, help="для воспроизводимости")
    # TODO: доля битых строк (например --broken-every N или --broken-ratio)
    return p.parse_args()


def make_event(event_id: int, rng) -> str:
    """Вернуть одну строку CSV (с '\\n' в конце)."""
    # TODO: user_id — случайный в разумном диапазоне
    # TODO: type — с НЕравномерными весами (view встречается чаще, чем refund)
    # TODO: produced_at — разброс по времени (а не одна и та же дата), формат на выбор, но один
    # TODO: amount — 0 для view/click, иначе положительное число с 2 знаками
    raise NotImplementedError


def make_broken_line(rng) -> str:
    """Вернуть «битую» строку."""
    # TODO: придумай 2–3 вида поломок: не хватает полей, текст вместо числа, неизвестный type...
    raise NotImplementedError


def main() -> None:
    args = parse_args()
    # TODO: rng = random.Random(args.seed)
    # TODO: писать строки в файл, пока размер не достигнет args.min_size_mb * 1024 * 1024
    #       (считать байты по ходу записи — не вызывать stat на каждой итерации)
    # TODO: в конце напечатать: сколько строк, сколько битых, итоговый размер
    #       — эти числа пригодятся, чтобы проверить счётчик в MapReduce.
    raise NotImplementedError


if __name__ == "__main__":
    main()
