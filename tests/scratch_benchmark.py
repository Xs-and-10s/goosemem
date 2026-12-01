#!/usr/bin/env python3
"""Paired comparison of raw, direct, and checked scratch scopes."""

from __future__ import annotations

import argparse
import statistics
import subprocess
import time
from pathlib import Path


def run(binary: Path, mode: str, rounds: int, chunk: int) -> tuple[float, str]:
    started = time.perf_counter()
    completed = subprocess.run(
        [str(binary), mode, str(rounds), str(chunk)],
        check=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
    )
    return time.perf_counter() - started, completed.stdout.strip()


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--binary", type=Path, required=True)
    parser.add_argument("--rounds", type=int, default=1_000_000)
    parser.add_argument("--chunk", type=int, default=16)
    parser.add_argument("--runs", type=int, default=11)
    args = parser.parse_args()

    modes = ["raw", "direct", "checked"]
    results = {mode: [] for mode in modes}
    outputs: dict[str, str] = {}
    for run_index in range(args.runs):
        order = modes if run_index % 2 == 0 else list(reversed(modes))
        for mode in order:
            elapsed, output = run(args.binary, mode, args.rounds, args.chunk)
            results[mode].append(elapsed)
            outputs[mode] = output

    expected = outputs["raw"].split()[1:]
    assert outputs["direct"].split()[1:] == expected, outputs
    assert outputs["checked"].split()[1:] == expected, outputs
    medians = {mode: statistics.median(results[mode]) for mode in modes}
    for mode in modes:
        print(f"{mode:7} median {medians[mode]:.6f}s")
    print(f"direct/raw  {medians['direct'] / medians['raw']:.3f}x")
    print(f"checked/raw {medians['checked'] / medians['raw']:.3f}x")
    for mode in modes:
        print(outputs[mode])


if __name__ == "__main__":
    main()
