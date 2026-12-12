#!/usr/bin/env python3
"""Отчёт по журналам load.py: пропускная способность, перцентили латентности
и проверка корректности ограничителя. Только стандартная библиотека.

Запуск на хосте: python3 redis/analyze.py redis/logs/<RUN_ID>-*.csv --limit N --window S
--limit и --window должны совпадать с LIMIT и WINDOW_S прогона: load.py печатает их
первой строкой. Без них берутся умолчания load.py (100 и 5).
"""
import argparse
import csv
import sys
from collections import Counter, defaultdict


def percentile(sorted_values: list, p: float) -> float:
    """Перцентиль методом ближайшего ранга: значение, не превышенное p % замеров."""
    if not sorted_values:
        return float("nan")
    rank = max(1, -(-len(sorted_values) * p // 100))  # ceil(n * p / 100)
    return sorted_values[int(rank) - 1]


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("files", nargs="+")
    ap.add_argument("--limit", type=int, default=100)
    ap.add_argument("--window", type=int, default=5)
    args = ap.parse_args()
    window_ms = args.window * 1000

    rows = []
    for path in args.files:
        with open(path, newline="") as f:
            for row in csv.DictReader(f):
                row["start_ns"] = int(row["start_ns"])
                row["latency_us"] = int(row["latency_us"])
                rows.append(row)
    if not rows:
        sys.exit("пустые журналы")

    ok = [r for r in rows if r["result"] != "error"]
    errors = len(rows) - len(ok)
    allowed = sum(1 for r in ok if r["result"] == "allowed")
    first = min(r["start_ns"] for r in rows)
    last = max(r["start_ns"] + r["latency_us"] * 1000 for r in rows)
    duration_s = (last - first) / 1e9
    lat_ms = sorted(r["latency_us"] / 1000 for r in ok)

    print(f"журналов: {len(args.files)}, операций: {len(rows)} "
          f"(разрешено {allowed}, отклонено {len(ok) - allowed}, ошибок {errors})")
    print(f"длительность: {duration_s:.2f} с, пропускная способность: {len(rows) / duration_s:.0f} оп/с")
    if errors:
        kinds = Counter(r["error"] for r in rows if r["result"] == "error")
        print("ошибки Redis: " + ", ".join(f"{k} {n}" for k, n in kinds.most_common()))
    if not ok:
        print("ПРОВЕРКА: нет успешных операций — проверять нечего")
        sys.exit(1)
    print("латентность, мс (успешные, все замеры вместе): "
          + ", ".join(f"p{p:g}={percentile(lat_ms, p):.3f}" for p in (50, 95, 99, 99.9))
          + f", max={lat_ms[-1]:.3f}")

    # --- Проверка корректности ---------------------------------------------
    # Окно клиента определяем по моменту его конца: время ответа + PTTL.
    # Внутри одного окна он одинаков (с точностью до латентности),
    # у соседних окон отличается не меньше чем на длину окна.
    by_client = defaultdict(list)
    no_ttl = 0
    for r in ok:
        counter, pttl = int(r["counter"]), int(r["pttl_ms"])
        if pttl < 0:
            no_ttl += 1  # у ключа нет срока: окно не закончится никогда
            continue
        end_ms = (r["start_ns"] + r["latency_us"] * 1000) / 1e6 + pttl
        by_client[r["client"]].append((end_ms, counter, r["result"], r["start_ns"]))

    windows = bad_seq = bad_decision = 0
    max_in_window = 0
    examples = []
    for client, recs in by_client.items():
        recs.sort()
        groups, cur = [], [recs[0]]
        for rec in recs[1:]:
            if rec[0] - cur[-1][0] > window_ms / 2:
                groups.append(cur)
                cur = []
            cur.append(rec)
        groups.append(cur)
        for g in groups:
            windows += 1
            counters = sorted(c for _, c, _, _ in g)
            m = len(counters)
            # 1) Redis выдал каждому запросу окна своё значение: ровно 1..M,
            #    без пропусков и повторов (иначе счёт не атомарен).
            if counters != list(range(1, m + 1)):
                bad_seq += 1
                if len(examples) < 5:
                    examples.append(f"{client}: значения {counters[:10]}…")
            # 2) Решение: разрешено ровно min(M, N) — ни лишних, ни зря отклонённых.
            n_allowed = sum(1 for _, _, res, _ in g if res == "allowed")
            if n_allowed != min(m, args.limit):
                bad_decision += 1
            max_in_window = max(max_in_window, n_allowed)

    # Для выводов: сколько разрешённых запросов одного клиента попало
    # в любой интервал длиной в окно (у фиксированного окна до 2N на стыке).
    max_sliding = 0
    for recs in by_client.values():
        times = sorted(s for _, _, res, s in recs if res == "allowed")
        j = 0
        for i, t in enumerate(times):
            while t - times[j] >= window_ms * 1_000_000:
                j += 1
            max_sliding = max(max_sliding, i - j + 1)

    print(f"клиентов: {len(by_client)}, окон: {windows}, лимит: {args.limit} за {args.window} с")
    print(f"  значения счётчика в окне не 1..M: {bad_seq} окон")
    print(f"  разрешено не min(M, N): {bad_decision} окон")
    print(f"  ключей без TTL (PTTL < 0): {no_ttl}")
    print(f"  максимум разрешённых в одном окне: {max_in_window}; "
          f"в любом интервале {args.window} с: {max_sliding}")
    for e in examples:
        print("   ", e)
    correct = bad_seq == 0 and bad_decision == 0 and no_ttl == 0
    print("ПРОВЕРКА:", "OK" if correct else "НАРУШЕНИЯ"
          + (" (были ошибки Redis — пропуски могут быть из-за них)" if errors and not correct else ""))
    sys.exit(0 if correct else 1)


if __name__ == "__main__":
    main()
