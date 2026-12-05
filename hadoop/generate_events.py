#!/usr/bin/env python3
"""Генератор CSV-файла событий для HDFS.

Поля (без строки заголовка): event_id,user_id,type,produced_at,amount
  event_id    — 1, 2, 3, ... (номер строки, битые строки тоже получают номер)
  user_id     — 1..100000
  type        — view, click, add_to_cart, purchase, refund (неравные веса)
  produced_at — ISO 8601 без зоны, 2026-09-01T00:00:00 .. 2026-11-30T23:59:59
  amount      — 0.00 для view/click, иначе положительное число с 2 знаками

Битые строки (доля --broken-ratio), три вида — mapper должен отбрасывать каждый:
  fields  — не 5 полей (одно поле потеряно);
  amount  — amount не число ("abc");
  type    — type не из списка ("unknown").

Размер: не меньше --min-size-mb мебибайт. Всё случайное — из random.Random(seed),
поэтому при одинаковых аргументах файл получается одинаковым байт в байт.

--out -  пишет CSV в stdout (для `hdfs dfs -put -`). Сводка всегда идёт в stderr.
"""
import argparse
import random
import sys
from datetime import datetime, timedelta

EVENT_TYPES = ["view", "click", "add_to_cart", "purchase", "refund"]
TYPE_WEIGHTS = [60, 25, 8, 5, 2]          # проценты: view чаще всего, refund реже всего
FREE_TYPES = {"view", "click"}             # у них amount = 0
BROKEN_KINDS = ["fields", "amount", "type"]

START = datetime(2026, 9, 1)
PERIOD_SECONDS = 91 * 24 * 3600            # 3 месяца


def parse_args() -> argparse.Namespace:
    p = argparse.ArgumentParser()
    p.add_argument("--out", required=True, help="путь к выходному CSV или '-' для stdout")
    p.add_argument("--min-size-mb", type=int, default=200)
    p.add_argument("--seed", type=int, default=42, help="для воспроизводимости")
    p.add_argument("--broken-ratio", type=float, default=0.001,
                   help="доля битых строк (0.001 = 0,1 %%)")
    return p.parse_args()


def make_event(event_id: int, rng: random.Random) -> tuple[str, str]:
    """Вернуть (тип, строка CSV с '\\n' в конце)."""
    user_id = rng.randint(1, 100_000)
    event_type = rng.choices(EVENT_TYPES, weights=TYPE_WEIGHTS)[0]
    produced_at = START + timedelta(seconds=rng.randrange(PERIOD_SECONDS))
    if event_type in FREE_TYPES:
        amount = 0.0
    else:
        # логнормальное: медиана e^3 ≈ 20, длинный хвост дорогих покупок
        amount = round(rng.lognormvariate(3.0, 1.0), 2) + 0.01
    line = f"{event_id},{user_id},{event_type},{produced_at:%Y-%m-%dT%H:%M:%S},{amount:.2f}\n"
    return event_type, line


def make_broken_line(event_id: int, rng: random.Random) -> tuple[str, str]:
    """Вернуть (вид поломки, «битая» строка с '\\n' в конце)."""
    _, good = make_event(event_id, rng)
    fields = good.rstrip("\n").split(",")
    kind = rng.choice(BROKEN_KINDS)
    if kind == "fields":
        del fields[rng.randrange(len(fields))]     # 4 поля вместо 5
    elif kind == "amount":
        fields[4] = "abc"
    else:  # type
        fields[2] = "unknown"
    return kind, ",".join(fields) + "\n"


def main() -> None:
    args = parse_args()
    rng = random.Random(args.seed)
    limit = args.min_size_mb * 1024 * 1024

    out = sys.stdout if args.out == "-" else open(args.out, "w", encoding="ascii", newline="")
    size = 0
    lines = 0
    by_type = {t: 0 for t in EVENT_TYPES}
    cents_by_type = {t: 0 for t in EVENT_TYPES}   # сумма amount в копейках
    by_broken = {k: 0 for k in BROKEN_KINDS}

    try:
        while size < limit:
            lines += 1
            if rng.random() < args.broken_ratio:
                kind, line = make_broken_line(lines, rng)
                by_broken[kind] += 1
            else:
                event_type, line = make_event(lines, rng)
                by_type[event_type] += 1
                # копейки берём из уже записанного текста "12.34" -> 1234:
                # сумма целых чисел точна, в отличие от суммы float
                amount_text = line.rstrip("\n").rsplit(",", 1)[1]
                cents_by_type[event_type] += int(amount_text.replace(".", ""))
            out.write(line)
            size += len(line)          # все символы ASCII → символов столько же, сколько байт
    finally:
        if out is not sys.stdout:
            out.close()
        else:
            out.flush()

    broken = sum(by_broken.values())
    log = sys.stderr
    print(f"lines={lines} good={lines - broken} broken={broken} bytes={size}", file=log)
    print("by_type " + " ".join(f"{t}={n}" for t, n in by_type.items()), file=log)
    print("sum_amount " + " ".join(f"{t}={c // 100}.{c % 100:02d}" for t, c in cents_by_type.items()),
          file=log)
    print("by_broken " + " ".join(f"{k}={n}" for k, n in by_broken.items()), file=log)


if __name__ == "__main__":
    main()
