#!/usr/bin/env python3
"""Independent acceptance model for direct and checked goosemem scratch."""

from __future__ import annotations

import argparse
import os
import random
import subprocess
from dataclasses import dataclass
from pathlib import Path


@dataclass(frozen=True)
class Mark:
    length: int
    depth: int
    serial: int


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
    capacity: int, max_depth: int, operations: int, initial_seed: int
) -> list[str]:
    data = bytearray()
    high_water = 0
    arena_blocked = 0
    allocations = 0
    bytes_added = 0
    invalid_ops = 0
    rewinds = 0
    arena_bytes_rewound = 0

    marks: list[Mark] = []
    next_serial = 0
    peak_depth = 0
    scratch_blocked = 0
    scopes = 0
    rollbacks = 0
    commits = 0
    invalid_ends = 0
    scratch_bytes_rewound = 0
    state = initial_seed

    def fill(count: int, byte: int) -> bool:
        nonlocal high_water, arena_blocked, allocations, bytes_added
        if count > capacity - len(data):
            arena_blocked += 1
            return False
        data.extend([byte] * count)
        if count:
            allocations += 1
            bytes_added += count
            high_water = max(high_water, len(data))
        return True

    for _ in range(operations):
        state = next_random(state)
        action = state % 6
        if action == 0:
            if len(marks) >= max_depth:
                scratch_blocked += 1
            else:
                next_serial += 1
                marks.append(Mark(len(data), len(marks) + 1, next_serial))
                scopes += 1
                peak_depth = max(peak_depth, len(marks))
        elif action == 1:
            fill(state % 11, state % 251)
        elif action == 2:
            if marks:
                mark = marks.pop()
                released = len(data) - mark.length
                del data[mark.length:]
                rollbacks += 1
                scratch_bytes_rewound += released
                rewinds += 1
                arena_bytes_rewound += released
            else:
                invalid_ends += 1
        elif action == 3:
            if marks:
                marks.pop()
                commits += 1
            else:
                invalid_ends += 1
        elif action == 4:
            invalid_ends += 1
        else:
            if marks:
                invalid_ops += 1
            else:
                before = len(data)
                fill(state % 5, state % 251)
                released = len(data) - before
                del data[before:]
                rewinds += 1
                arena_bytes_rewound += released

    return [
        "sequence", str(capacity), str(max_depth), str(operations),
        str(initial_seed), str(state), str(len(data)), str(high_water),
        str(arena_blocked), str(allocations), str(bytes_added), str(invalid_ops),
        str(rewinds), str(arena_bytes_rewound), str(len(marks)), str(peak_depth),
        str(scratch_blocked), str(scopes), str(rollbacks), str(commits),
        str(invalid_ends), str(scratch_bytes_rewound), str(sum(data)), str(len(marks)),
    ]


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--binary", type=Path, required=True)
    parser.add_argument("--goose", type=Path, required=True)
    parser.add_argument("--goose-home", type=Path, required=True)
    args = parser.parse_args()
    checks = 0

    assert invoke(args.binary, "contract") == [
        "contract", "false", "false", "true", "false", "3", "0", "true",
        "0", "false", "0", "0", "0", "false", "true", "true", "false",
        "0", "0", "false", "1", "true", "true", "false", "3", "0",
        "false", "true", "false", "2", "3", "10", "1", "3", "9", "294",
        "2", "0", "2", "2", "4", "2", "2", "4", "7", "16",
    ]
    checks += 24

    cases = [
        (0, 0, 0, 1), (0, 0, 100, 7), (0, 3, 100, 19),
        (1, 1, 1, 1), (1, 1, 100, 29), (31, 3, 10000, 97),
        (1000, 8, 10000, 41),
    ]
    rng = random.Random(0x5C2A7C4)
    for _ in range(80):
        cases.append(
            (
                rng.randrange(0, 2049),
                rng.randrange(0, 17),
                rng.randrange(0, 3000),
                rng.randrange(1, 2147483647),
            )
        )
    for case in cases:
        assert invoke(args.binary, "sequence", *case) == expected_sequence(*case), case
        checks += 8

    bad_argv = [
        [], ["unknown"], ["contract", "extra"],
        ["sequence", "-1", "1", "1", "1"],
        ["sequence", "1", "-1", "1", "1"],
        ["sequence", "1", "1", "-1", "1"],
        ["sequence", "1", "1", "1", "0"],
    ]
    for argv in bad_argv:
        completed = subprocess.run(
            [str(args.binary), *argv], stdout=subprocess.PIPE, stderr=subprocess.PIPE
        )
        assert completed.returncode == 2, (argv, completed.returncode)
        checks += 1

    repository = Path(__file__).resolve().parents[1]
    environment = os.environ.copy()
    environment["GOOSE_HOME"] = str(args.goose_home)
    rejected = [
        ("scratch_escape.goose", "returning a reference rooted in arena.bytes"),
        ("live_prefix_across_helper.goose", "cannot call temporary, which shrinks arena.bytes"),
    ]
    for filename, diagnostic in rejected:
        completed = subprocess.run(
            [
                str(args.goose), "check", str(repository / "tests" / "fixtures" / filename),
                "--offline",
            ],
            cwd=repository,
            env=environment,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
        )
        assert completed.returncode != 0, filename
        assert diagnostic in completed.stderr, (filename, completed.stderr)
        checks += 1

    print(f"ok: {checks} scratch acceptance checks")


if __name__ == "__main__":
    main()
