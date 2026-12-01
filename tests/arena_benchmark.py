#!/usr/bin/env python3
"""Paired comparison of goosemem's checked arena and equivalent direct growth."""

from __future__ import annotations

import argparse
import statistics
import subprocess
import time
from pathlib import Path


def run(binary: Path, mode: str, operations: int, chunk: int) -> tuple[float, str]:
    started = time.perf_counter()
    completed = subprocess.run(
        [str(binary), mode, str(operations), str(chunk)],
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
    parser.add_argument("--chunk", type=int, default=16)
    parser.add_argument("--runs", type=int, default=11)
    args = parser.parse_args()

    results: dict[str, list[float]] = {"checked": [], "direct": []}
    outputs: dict[str, str] = {}
    for run_index in range(args.runs):
        order = ["checked", "direct"] if run_index % 2 == 0 else ["direct", "checked"]
        for mode in order:
            elapsed, output = run(args.binary, mode, args.operations, args.chunk)
            results[mode].append(elapsed)
            outputs[mode] = output

    assert outputs["checked"].split()[1:] == outputs["direct"].split()[1:], outputs
    checked = statistics.median(results["checked"])
    direct = statistics.median(results["direct"])
    print(f"checked median {checked:.6f}s")
    print(f"direct  median {direct:.6f}s")
    print(f"checked/direct {checked / direct:.3f}x")
    print(outputs["checked"])
    print(outputs["direct"])


if __name__ == "__main__":
    main()
