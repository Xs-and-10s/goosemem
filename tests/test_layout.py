#!/usr/bin/env python3
"""Independent oracle for goosemem offset-aligned byte reservations."""

from __future__ import annotations

import argparse
import os
import random
import subprocess
from pathlib import Path


ARENA_OK = 0
ARENA_AT_CAPACITY = 1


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


def expected_sequence(
    mode: str, capacity: int, operations: int, initial_seed: int
) -> list[str]:
    used = 0
    high_water = 0
    blocked = 0
    allocations = 0
    bytes_added = 0
    state = initial_seed
    trace = 0

    for _ in range(operations):
        state = next_random(state)
        size = state % 33
        alignment = 1 << (state % 9)
        ceiling = min(capacity, used + state % 65) if state % 3 == 0 else capacity
        padding = (-used) % alignment
        consumed = padding + size
        if consumed > ceiling - used:
            error = ARENA_AT_CAPACITY
            start = 0
            padding = 0
            consumed = 0
            blocked += 1
        else:
            error = ARENA_OK
            start = used + padding
            used += consumed
            if consumed:
                allocations += 1
                bytes_added += consumed
                high_water = max(high_water, used)
        trace = (trace + start * 31 + padding * 17 + consumed * 13 + error * 7) % 1000003

    return [
        "sequence", mode, str(capacity), str(operations), str(initial_seed), str(state),
        str(used), str(high_water), str(blocked), str(allocations), str(bytes_added),
        "0", str(trace), "0",
    ]


def assert_compile_fails(goose: Path, goose_home: Path, fixture: Path) -> None:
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
    assert "expected a value of type Pair&, got u8" in completed.stdout, completed.stdout


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--binary", type=Path, required=True)
    parser.add_argument("--goose", type=Path, required=True)
    parser.add_argument("--goose-home", type=Path, required=True)
    args = parser.parse_args()
    checks = 0

    assert invoke(args.binary, "layout") == ["layout", "9", "16"]
    checks += 2

    common_contract = [
        "4", "4", "3", "-1", "-1", "-1",
        "0", "0", "3", "0",
        "8", "5", "7", "0",
        "16", "6", "6", "0",
        "16", "0", "0", "0",
        "0", "-1", "1",
        "32", "16", "17", "0",
        "-1", "1", "-1", "1", "-1", "1",
        "-1", "2", "true", "0",
        "64", "33", "33", "4", "4", "33", "4",
    ]
    assert invoke(args.binary, "contract", "fixed") == [
        "contract", "fixed", *common_contract, "165",
    ]
    assert invoke(args.binary, "contract", "growable") == [
        "contract", "growable", *common_contract, "-1",
    ]
    checks += 34

    cases = [
        (0, 0, 1), (0, 100, 7), (1, 1, 1), (1, 100, 19),
        (2, 1000, 29), (31, 10000, 97), (1000, 10000, 41),
    ]
    rng = random.Random(0xA119ED)
    for _ in range(80):
        cases.append(
            (rng.randrange(0, 4097), rng.randrange(0, 3000), rng.randrange(1, 2147483647))
        )
    for case in cases:
        for mode in ("fixed", "growable"):
            assert invoke(args.binary, "sequence", mode, *case) == expected_sequence(mode, *case), (
                mode,
                case,
            )
            checks += 8

    bad_argv = [
        [], ["unknown"], ["layout", "extra"], ["contract"],
        ["contract", "unknown"], ["sequence", "fixed", "-1", "1", "1"],
        ["sequence", "fixed", "4097", "1", "1"],
        ["sequence", "fixed", "1", "-1", "1"],
        ["sequence", "fixed", "1", "1", "0"],
        ["sequence", "unknown", "1", "1", "1"],
    ]
    for argv in bad_argv:
        completed = subprocess.run(
            [str(args.binary), *argv], stdout=subprocess.PIPE, stderr=subprocess.PIPE
        )
        assert completed.returncode == 2, (argv, completed.returncode)
        checks += 1

    assert_compile_fails(
        args.goose,
        args.goose_home,
        Path(__file__).parent / "fixtures" / "typed_byte_reinterpret.goose",
    )
    checks += 1
    print(f"ok: {checks} layout acceptance checks")


if __name__ == "__main__":
    main()
