#!/usr/bin/env python3
"""Small local comparison against Goose's unbounded stdlib slot_pool."""

from __future__ import annotations

import argparse
import statistics
import subprocess
import time
from pathlib import Path


def run(binary: Path, mode: str, items: int, rounds: int) -> tuple[float, str]:
    started = time.perf_counter()
    completed = subprocess.run(
        [str(binary), mode, str(items), str(rounds)],
        check=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
    )
    return time.perf_counter() - started, completed.stdout.strip()


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--binary", type=Path, required=True)
    parser.add_argument("--items", type=int, default=500_000)
    parser.add_argument("--rounds", type=int, default=20)
    parser.add_argument("--runs", type=int, default=5)
    args = parser.parse_args()

    results: dict[str, list[float]] = {"bounded": [], "stdlib": []}
    outputs: dict[str, str] = {}
    for run_index in range(args.runs):
        order = ["bounded", "stdlib"] if run_index % 2 == 0 else ["stdlib", "bounded"]
        for mode in order:
            elapsed, output = run(args.binary, mode, args.items, args.rounds)
            results[mode].append(elapsed)
            outputs[mode] = output

    bounded_fields = outputs["bounded"].split()
    stdlib_fields = outputs["stdlib"].split()
    assert bounded_fields[1:] == stdlib_fields[1:], outputs
    bounded = statistics.median(results["bounded"])
    stdlib = statistics.median(results["stdlib"])
    print(f"bounded median {bounded:.6f}s")
    print(f"stdlib  median {stdlib:.6f}s")
    print(f"bounded/stdlib {bounded / stdlib:.3f}x")
    print(outputs["bounded"])
    print(outputs["stdlib"])


if __name__ == "__main__":
    main()
