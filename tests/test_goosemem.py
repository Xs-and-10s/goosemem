#!/usr/bin/env python3
"""Independent acceptance model for goosemem handles and bounded pools."""

from __future__ import annotations

import argparse
import random
import subprocess
from dataclasses import dataclass
from pathlib import Path


@dataclass(frozen=True)
class Handle:
    slot: int
    serial: int


class PoolModel:
    def __init__(self, capacity: int) -> None:
        self.capacity = capacity
        self.items: list[tuple[int, int]] = []
        self.serials: list[int] = []
        self.occupied: list[bool] = []
        self.free: list[int] = []
        self.live = 0
        self.high = 0
        self.blocked = 0
        self.allocations = 0
        self.releases = 0
        self.stale = 0

    def insert(self, value: tuple[int, int]) -> tuple[Handle, int]:
        if self.free:
            slot = self.free.pop()
            self.serials[slot] += 1
            self.items[slot] = value
            self.occupied[slot] = True
        elif len(self.items) < self.capacity:
            slot = len(self.items)
            self.items.append(value)
            self.serials.append(1)
            self.occupied.append(True)
        else:
            self.blocked += 1
            return Handle(-1, 0), 1
        self.live += 1
        self.high = max(self.high, self.live)
        self.allocations += 1
        return Handle(slot, self.serials[slot]), 0

    def remove(self, handle: Handle) -> bool:
        if (
            handle.slot < 0
            or handle.slot >= len(self.items)
            or not self.occupied[handle.slot]
            or self.serials[handle.slot] != handle.serial
        ):
            self.stale += 1
            return False
        self.occupied[handle.slot] = False
        self.free.append(handle.slot)
        self.live -= 1
        self.releases += 1
        return True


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


def expected_churn(capacity: int, operations: int, initial_seed: int) -> list[str]:
    pool = PoolModel(capacity)
    handles: list[Handle] = []
    state = initial_seed
    for step in range(operations):
        state = next_random(state)
        if handles and state % 4 == 0:
            index = state % len(handles)
            old = handles[index]
            assert pool.remove(old)
            moved = handles.pop()
            if index < len(handles):
                handles[index] = moved
            if step % 11 == 0:
                assert not pool.remove(old)
        else:
            value = step * 17 + state % 997
            handle, error = pool.insert((value, step))
            if error == 0:
                handles.append(handle)
            else:
                assert error == 1

    checksum = 0
    for handle in handles:
        value, tag = pool.items[handle.slot]
        checksum += value * 3 + tag * 5 + handle.slot * 7 + handle.serial * 11
    assert len(handles) == pool.live
    return [
        "churn", str(capacity), str(operations), str(initial_seed), str(state),
        str(len(pool.items)), str(pool.live), str(pool.high), str(pool.blocked),
        str(pool.allocations), str(pool.releases), str(pool.stale), str(checksum),
    ]


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--binary", type=Path, required=True)
    args = parser.parse_args()
    checks = 0

    assert invoke(args.binary, "contract") == [
        "contract", "false", "true", "false",
        "0", "1", "1", "1", "-1", "1", "0", "2",
        "false", "true", "40", "2", "2", "2", "2", "1", "3", "1", "1",
    ]
    checks += 12

    assert invoke(args.binary, "serial-exhaustion") == [
        "serial-exhaustion", "-1", "0", "2", "false",
        "1", "0", "1", "1", "1", "1", "1",
    ]
    checks += 8

    assert invoke(args.binary, "generic") == ["generic", "7", "11", "13", "17"]
    checks += 4

    cases = [
        (0, 0, 1), (0, 31, 7), (1, 1, 1), (1, 100, 19),
        (2, 1000, 29), (7, 5000, 41), (31, 10000, 97),
    ]
    rng = random.Random(0x6005E)
    for _ in range(80):
        cases.append((rng.randrange(0, 65), rng.randrange(0, 3000), rng.randrange(1, 2147483647)))
    for case in cases:
        assert invoke(args.binary, "churn", *case) == expected_churn(*case), case
        checks += 8

    bad_argv = [
        [], ["unknown"], ["contract", "extra"], ["churn", "-1", "1", "1"],
        ["churn", "1", "-1", "1"], ["churn", "1", "1", "0"], ["churn", "1", "1"],
    ]
    for argv in bad_argv:
        completed = subprocess.run(
            [str(args.binary), *argv], stdout=subprocess.PIPE, stderr=subprocess.PIPE
        )
        assert completed.returncode == 2, (argv, completed.returncode)
        checks += 1

    print(f"ok: {checks} goosemem acceptance checks")


if __name__ == "__main__":
    main()
