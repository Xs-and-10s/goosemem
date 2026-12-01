#!/usr/bin/env python3
"""Paired overhead comparison for offset-aligned fixed reservations."""

from __future__ import annotations

import argparse
import statistics
import subprocess
import time
from pathlib import Path


MODES = ("aligned", "fill", "manual")


def run(binary: Path, mode: str, operations: int, size: int, alignment: int) -> tuple[float, str]:
    started = time.perf_counter()
    completed = subprocess.run(
        [str(binary), mode, str(operations), str(size), str(alignment)],
        check=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
    )
    return time.perf_counter() - started, completed.stdout.strip()


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--binary", type=Path, required=True)
    parser.add_argument("--operations", type=int, default=1_000_000)
    parser.add_argument("--size", type=int, default=16)
    parser.add_argument("--alignment", type=int, default=16)
    parser.add_argument("--runs", type=int, default=11)
    args = parser.parse_args()

    results = {mode: [] for mode in MODES}
    outputs: dict[str, str] = {}
    for run_index in range(args.runs):
        order = list(MODES)
        shift = run_index % len(order)
        order = order[shift:] + order[:shift]
        for mode in order:
            elapsed, output = run(
                args.binary, mode, args.operations, args.size, args.alignment
            )
            results[mode].append(elapsed)
            outputs[mode] = output

    expected = outputs["aligned"].split()[1:]
    assert outputs["fill"].split()[1:] == expected, outputs
    assert outputs["manual"].split()[1:] == expected, outputs
    medians = {mode: statistics.median(values) for mode, values in results.items()}
    for mode in MODES:
        print(f"{mode:7s} median {medians[mode]:.6f}s")
    print(f"aligned/fill   {medians['aligned'] / medians['fill']:.3f}x")
    print(f"aligned/manual {medians['aligned'] / medians['manual']:.3f}x")
    for mode in MODES:
        print(outputs[mode])


if __name__ == "__main__":
    main()
