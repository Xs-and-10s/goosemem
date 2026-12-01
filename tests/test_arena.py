#!/usr/bin/env python3
"""Independent acceptance model for goosemem bounded byte arenas."""

from __future__ import annotations

import argparse
import random
import subprocess
from pathlib import Path


def invoke(binary: Path, *args: object) -> list[str]:
    completed = subprocess.run(
        [str(binary), *(str(arg) for arg in args)],
        check=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
    )
    return completed.stdout.strip().split()


def next_random(state: int) -> int:
    return state * 48271 % 2147483647


def expected_sequence(capacity: int, operations: int, initial_seed: int) -> list[str]:
    data = bytearray()
    high_water = 0
    blocked = 0
    allocations = 0
    state = initial_seed

    for _ in range(operations):
        state = next_random(state)
        count = state % 17
        byte = state % 251
        if state % 3 == 0:
            ceiling = min(capacity, len(data) + state % 9)
        else:
            ceiling = capacity
        if count > ceiling - len(data):
            blocked += 1
            continue
        data.extend([byte] * count)
        if count:
            allocations += 1
            high_water = max(high_water, len(data))

    return [
        "sequence", str(capacity), str(operations), str(initial_seed), str(state),
        str(len(data)), str(high_water), str(blocked), str(allocations),
        str(len(data)), "0", str(sum(data)),
    ]


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--binary", type=Path, required=True)
    args = parser.parse_args()
    checks = 0

    assert invoke(args.binary, "contract") == [
        "contract", "false", "false", "true", "false",
        "0", "5", "0", "0", "5", "3", "0", "-1", "1",
        "-1", "2", "0", "3", "-1", "3", "8", "0", "0",
        "8", "4", "0", "-1", "2", "-1", "1", "true", "532", "false", "0",
        "12", "12", "12", "2", "3", "12", "3", "0", "1",
    ]
    checks += 24

    cases = [
        (0, 0, 1), (0, 100, 7), (1, 1, 1), (1, 100, 19),
        (2, 1000, 29), (31, 10000, 97), (1000, 10000, 41),
    ]
    rng = random.Random(0xA8E4A)
    for _ in range(80):
        cases.append(
            (rng.randrange(0, 2049), rng.randrange(0, 3000), rng.randrange(1, 2147483647))
        )
    for case in cases:
        assert invoke(args.binary, "sequence", *case) == expected_sequence(*case), case
        checks += 8

    bad_argv = [
        [], ["unknown"], ["contract", "extra"], ["sequence", "-1", "1", "1"],
        ["sequence", "1", "-1", "1"], ["sequence", "1", "1", "0"],
        ["sequence", "1", "1"],
    ]
    for argv in bad_argv:
        completed = subprocess.run(
            [str(args.binary), *argv], stdout=subprocess.PIPE, stderr=subprocess.PIPE
        )
        assert completed.returncode == 2, (argv, completed.returncode)
        checks += 1

    print(f"ok: {checks} arena acceptance checks")


if __name__ == "__main__":
    main()
