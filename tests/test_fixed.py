#!/usr/bin/env python3
"""Independent acceptance model for caller-backed fixed arenas."""

from __future__ import annotations

import argparse
import os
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
    data = bytearray(capacity)
    used = 0
    high_water = 0
    blocked = 0
    allocations = 0
    state = initial_seed

    for _ in range(operations):
        state = next_random(state)
        count = state % 17
        byte = state % 251
        ceiling = min(capacity, used + state % 9) if state % 3 == 0 else capacity
        if count > ceiling - used:
            blocked += 1
            continue
        data[used:used + count] = bytes([byte]) * count
        used += count
        if count:
            allocations += 1
            high_water = max(high_water, used)

    return [
        "sequence", str(capacity), str(operations), str(initial_seed), str(state),
        str(used), str(high_water), str(blocked), str(allocations), str(used),
        "0", str(sum(data[:used])),
    ]


def assert_compile_fails(goose: Path, goose_home: Path, fixture: Path, phrase: str) -> None:
    environment = os.environ.copy()
    environment["GOOSE_HOME"] = str(goose_home)
    completed = subprocess.run(
        [str(goose), "check", str(fixture), "--offline"],
        env=environment,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
    )
    assert completed.returncode != 0, fixture
    assert phrase in completed.stdout, completed.stdout


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--binary", type=Path, required=True)
    parser.add_argument("--goose", type=Path, required=True)
    parser.add_argument("--goose-home", type=Path, required=True)
    args = parser.parse_args()
    checks = 0

    assert invoke(args.binary, "contract") == [
        "contract", "12", "0", "0", "5", "0", "0", "5", "3", "0", "-1",
        "1", "-1", "2", "0", "3", "-1", "3", "8", "0", "0", "8", "4", "0",
        "true", "532", "true", "false", "8", "4", "0", "false", "false", "0",
        "12", "12", "12", "1", "4", "16", "3", "1", "4", "0", "1",
    ]
    checks += 29

    cases = [
        (0, 0, 1), (0, 100, 7), (1, 1, 1), (1, 100, 19),
        (2, 1000, 29), (31, 10000, 97), (1000, 10000, 41),
    ]
    rng = random.Random(0xF17EDA)
    for _ in range(80):
        cases.append(
            (rng.randrange(0, 2049), rng.randrange(0, 3000), rng.randrange(1, 2147483647))
        )
    for case in cases:
        assert invoke(args.binary, "sequence", *case) == expected_sequence(*case), case
        checks += 8

    bad_argv = [
        [], ["unknown"], ["contract", "extra"], ["sequence", "-1", "1", "1"],
        ["sequence", "2049", "1", "1"], ["sequence", "1", "-1", "1"],
        ["sequence", "1", "1", "0"], ["sequence", "1", "1"],
    ]
    for argv in bad_argv:
        completed = subprocess.run(
            [str(args.binary), *argv], stdout=subprocess.PIPE, stderr=subprocess.PIPE
        )
        assert completed.returncode == 2, (argv, completed.returncode)
        checks += 1

    fixture_dir = Path(__file__).parent / "fixtures"
    assert_compile_fails(
        args.goose,
        args.goose_home,
        fixture_dir / "fixed_arena_escape.goose",
        "returning a reference rooted in backing",
    )
    assert_compile_fails(
        args.goose,
        args.goose_home,
        fixture_dir / "fixed_view_escape.goose",
        "returning a reference rooted in backing",
    )
    checks += 2

    print(f"ok: {checks} fixed-arena acceptance checks")


if __name__ == "__main__":
    main()
