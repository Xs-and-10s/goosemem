#!/usr/bin/env python3
"""Paired fixed-backing, growable-arena, and raw-fixed comparison."""

from __future__ import annotations

import argparse
import os
import statistics
import subprocess
import sys
import time
from pathlib import Path


MODES = ("fixed", "growable", "raw-fixed")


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


def rss_bytes(binary: Path, mode: str, operations: int, chunk: int) -> int | None:
    if not hasattr(os, "fork") or not hasattr(os, "wait4"):
        return None
    executable = str(binary.resolve())
    arguments = [executable, mode, str(operations), str(chunk)]
    pid = os.fork()
    if pid == 0:
        null = os.open(os.devnull, os.O_WRONLY)
        os.dup2(null, 1)
        os.dup2(null, 2)
        os.execv(executable, arguments)
    _, status, usage = os.wait4(pid, 0)
    if status != 0:
        raise RuntimeError(f"RSS child failed with status {status}: {arguments}")
    # Darwin reports bytes; Linux and most other Unix targets report KiB.
    return int(usage.ru_maxrss if sys.platform == "darwin" else usage.ru_maxrss * 1024)


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--binary", type=Path, required=True)
    parser.add_argument("--operations", type=int, default=1_000_000)
    parser.add_argument("--chunk", type=int, default=16)
    parser.add_argument("--runs", type=int, default=11)
    args = parser.parse_args()

    results = {mode: [] for mode in MODES}
    outputs: dict[str, str] = {}
    for run_index in range(args.runs):
        order = list(MODES)
        shift = run_index % len(order)
        order = order[shift:] + order[:shift]
        for mode in order:
            elapsed, output = run(args.binary, mode, args.operations, args.chunk)
            results[mode].append(elapsed)
            outputs[mode] = output

    expected = outputs["fixed"].split()[1:]
    assert outputs["growable"].split()[1:] == expected, outputs
    assert outputs["raw-fixed"].split()[1:] == expected, outputs
    medians = {mode: statistics.median(values) for mode, values in results.items()}
    for mode in MODES:
        print(f"{mode:9s} median {medians[mode]:.6f}s")
    print(f"fixed/raw-fixed {medians['fixed'] / medians['raw-fixed']:.3f}x")
    print(f"fixed/growable  {medians['fixed'] / medians['growable']:.3f}x")

    for mode in MODES:
        rss = rss_bytes(args.binary, mode, args.operations, args.chunk)
        if rss is not None:
            print(f"{mode:9s} rss {rss / (1024 * 1024):.2f} MiB")
    for mode in MODES:
        print(outputs[mode])


if __name__ == "__main__":
    main()
