#!/usr/bin/env python3
"""Generate the large, deterministic fixtures (seeded) that are not committed.

    python3 experiments/final_eval/skills/make_fixtures.py

S05 (audit-ledger): sales.csv and inventory.csv, large enough that hashing or
scanning one takes ~0.1 s, so the four audit steps overlap when run in parallel.
S08 (log-triage): app.log and worker.log, likewise.
"""

import os
import random

HERE = os.path.dirname(os.path.abspath(__file__))


def csv_file(path, rows, cols, seed):
    rnd = random.Random(seed)
    with open(path, "w", newline="") as f:
        f.write(",".join(cols) + "\n")
        for i in range(rows):
            cells = []
            for c in cols:
                if rnd.random() < 0.03:
                    cells.append("")           # empty cell
                elif c.endswith("id"):
                    cells.append(str(i + 1))
                elif c in ("qty", "stock"):
                    cells.append(str(rnd.randint(0, 500)))
                elif c in ("price", "unit_cost"):
                    cells.append(f"{rnd.uniform(1, 999):.2f}")
                else:
                    cells.append(rnd.choice(["north", "south", "east", "west", "online"]) + str(rnd.randint(1, 40)))
            f.write(",".join(cells) + "\n")


def log_file(path, lines, seed):
    rnd = random.Random(seed)
    lv = ["INFO"] * 14 + ["WARN"] * 4 + ["ERROR"] * 2
    with open(path, "w") as f:
        for i in range(lines):
            level = rnd.choice(lv)
            t = f"2026-12-0{1 + i % 9}T{(i // 3600) % 24:02d}:{(i // 60) % 60:02d}:{i % 60:02d}Z"
            if level == "ERROR":
                code = f"E{rnd.choice([1001, 1002, 1002, 1003, 2040, 2040, 2040, 3100, 4004, 5000]):04d}"
                f.write(f"{t} ERROR {code} request {i} failed in handler {rnd.randint(1, 9)}\n")
            else:
                f.write(f"{t} {level} request {i} handled in {rnd.randint(1, 900)} ms\n")


def main():
    s5 = os.path.join(HERE, "S05_audit_ledger", "bundle")
    csv_file(os.path.join(s5, "sales.csv"), 150_000, ["order_id", "region", "qty", "price"], 5)
    csv_file(os.path.join(s5, "inventory.csv"), 120_000, ["sku_id", "warehouse", "stock", "unit_cost", "supplier"], 6)
    s8 = os.path.join(HERE, "S08_shell_same_file", "bundle")
    log_file(os.path.join(s8, "app.log"), 200_000, 8)
    log_file(os.path.join(s8, "worker.log"), 150_000, 9)
    for p in ("S05_audit_ledger/bundle/sales.csv", "S05_audit_ledger/bundle/inventory.csv",
              "S08_shell_same_file/bundle/app.log", "S08_shell_same_file/bundle/worker.log"):
        print(p, os.path.getsize(os.path.join(HERE, p)))


if __name__ == "__main__":
    main()
