import std;
import os;
import goosemem from "..";

let MAX_CAPACITY:   i64 = 4096;
let MAX_OPERATIONS: i64 = 1000000;

var FIXED_BACKING: u8[4096] = [165; 4096];

struct PackedProbe { head: u8, tail: i64 }
struct PaddedProbe { head: u8, pad, tail: i64 }

fn fail_usage() {
    write_stderr("usage: layout_contract layout\n");
    write_stderr("       layout_contract contract fixed|growable\n");
    write_stderr("       layout_contract sequence fixed|growable CAPACITY OPERATIONS SEED\n");
    exit(2);
}

fn argument(index: i64) -> u8[>..] {
    var text: u8[>..] = [];
    arg(index, text);
    return text;
}

fn parse_bounded(index: i64, minimum: i64, maximum: i64) -> i64 {
    let value, ok = parse_int(argument(index));
    guard ok && value >= minimum && value <= maximum else {
        fail_usage();
        return 0;
    }
    return value;
}

fn next_random(state: i64) -> i64 { return (state * 48271) % 2147483647; }

fn checksum(bytes: const u8[:]) -> i64 {
    var sum: i64 = 0;
    for byte in bytes { sum += byte; }
    return sum;
}

fn trace_step(trace: i64, reservation: goosemem::OffsetReservation, error: i64) -> i64 {
    let start = if error == goosemem::ARENA_OK { reservation.span.start } else { 0 };
    return (trace + start * 31 + reservation.padding * 17 +
        reservation.consumed * 13 + error * 7) % 1000003;
}

fn run_layout() {
    let packed = [PackedProbe { head: 1, tail: 2 }];
    let padded = [PaddedProbe { head: 1, tail: 2 }];
    print("layout ", bytes_of(packed).len, " ", bytes_of(padded).len);
}

fn run_fixed_contract() {
    var state = goosemem::FixedArenaState { .. };
    let arena = goosemem::fixed_arena(state, FIXED_BACKING[..64], 11);
    let root = goosemem::fixed_root_budget(arena);

    let bad_zero, e0 = goosemem::try_fixed_reserve_offset_aligned(arena, root, 1, 0);
    let bad_three, e3 = goosemem::try_fixed_reserve_offset_aligned(arena, root, 1, 3);
    let bad_size, en = goosemem::try_fixed_reserve_offset_aligned(arena, root, -1, 8);
    let a, ea = goosemem::try_fixed_reserve_offset_aligned(arena, root, 3, 1);
    let b, eb = goosemem::try_fixed_reserve_offset_aligned(arena, root, 2, 8);
    let z, ez = goosemem::try_fixed_reserve_offset_aligned(arena, root, 0, 16);
    let zn, ezn = goosemem::try_fixed_reserve_offset_aligned(arena, root, 0, 16);
    let child, child_error = goosemem::fixed_sub_budget(arena, root, 7);
    let blocked, blocked_error =
        goosemem::try_fixed_reserve_offset_aligned(arena, child, 8, 8);
    let c, ec = goosemem::try_fixed_reserve_offset_aligned(arena, root, 1, 32);
    let too_large, too_large_error =
        goosemem::try_fixed_reserve_offset_aligned(arena, root, 32, 64);
    let huge_alignment, huge_alignment_error = goosemem::try_fixed_reserve_offset_aligned(
        arena, root, 1, 4611686018427387904,
    );
    let huge_size, huge_size_error = goosemem::try_fixed_reserve_offset_aligned(
        arena, root, 9223372036854775807, 1,
    );
    let foreign, foreign_error = goosemem::try_fixed_reserve_offset_aligned(
        arena,
        goosemem::Budget { identity: 99, ceiling: 64 },
        1,
        1,
    );
    let c_view, c_found = goosemem::fixed_view(arena, c.span);
    let stats = goosemem::fixed_stats(arena);
    guard goosemem::fixed_offset_reservation_valid(arena, a) &&
        goosemem::fixed_offset_reservation_valid(arena, b) &&
        goosemem::fixed_offset_reservation_valid(arena, z) &&
        goosemem::fixed_offset_reservation_valid(arena, zn) &&
        goosemem::fixed_offset_reservation_valid(arena, c) else {
        abort("fixed reservation invariant");
    }
    print(
        "contract fixed ", e0, " ", e3, " ", en, " ",
        bad_zero.span.start, " ", bad_three.span.start, " ", bad_size.span.start, " ",
        a.span.start, " ", a.padding, " ", a.consumed, " ", ea, " ",
        b.span.start, " ", b.padding, " ", b.consumed, " ", eb, " ",
        z.span.start, " ", z.padding, " ", z.consumed, " ", ez, " ",
        zn.span.start, " ", zn.padding, " ", zn.consumed, " ", ezn, " ",
        child_error, " ", blocked.span.start, " ", blocked_error, " ",
        c.span.start, " ", c.padding, " ", c.consumed, " ", ec, " ",
        too_large.span.start, " ", too_large_error, " ",
        huge_alignment.span.start, " ", huge_alignment_error, " ",
        huge_size.span.start, " ", huge_size_error, " ",
        foreign.span.start, " ", foreign_error, " ", c_found, " ", checksum(c_view), " ",
        stats.capacity, " ", stats.current, " ", stats.high_water, " ",
        stats.blocked, " ", stats.allocations, " ", stats.bytes_added, " ",
        stats.invalid_ops, " ", FIXED_BACKING[63],
    );
}

fn run_growable_contract() {
    var arena = goosemem::ByteArena { .. };
    assert(goosemem::init_arena(arena, 64, 11));
    let root = goosemem::root_budget(arena);

    let bad_zero, e0 = goosemem::try_reserve_offset_aligned(arena, root, 1, 0);
    let bad_three, e3 = goosemem::try_reserve_offset_aligned(arena, root, 1, 3);
    let bad_size, en = goosemem::try_reserve_offset_aligned(arena, root, -1, 8);
    let a, ea = goosemem::try_reserve_offset_aligned(arena, root, 3, 1);
    let b, eb = goosemem::try_reserve_offset_aligned(arena, root, 2, 8);
    let z, ez = goosemem::try_reserve_offset_aligned(arena, root, 0, 16);
    let zn, ezn = goosemem::try_reserve_offset_aligned(arena, root, 0, 16);
    let child, child_error = goosemem::sub_budget(arena, root, 7);
    let blocked, blocked_error = goosemem::try_reserve_offset_aligned(arena, child, 8, 8);
    let c, ec = goosemem::try_reserve_offset_aligned(arena, root, 1, 32);
    let too_large, too_large_error =
        goosemem::try_reserve_offset_aligned(arena, root, 32, 64);
    let huge_alignment, huge_alignment_error = goosemem::try_reserve_offset_aligned(
        arena, root, 1, 4611686018427387904,
    );
    let huge_size, huge_size_error = goosemem::try_reserve_offset_aligned(
        arena, root, 9223372036854775807, 1,
    );
    let foreign, foreign_error = goosemem::try_reserve_offset_aligned(
        arena,
        goosemem::Budget { identity: 99, ceiling: 64 },
        1,
        1,
    );
    let c_view, c_found = goosemem::view(arena, c.span);
    let stats = goosemem::arena_stats(arena);
    guard goosemem::offset_reservation_valid(arena, a) &&
        goosemem::offset_reservation_valid(arena, b) &&
        goosemem::offset_reservation_valid(arena, z) &&
        goosemem::offset_reservation_valid(arena, zn) &&
        goosemem::offset_reservation_valid(arena, c) else {
        abort("growable reservation invariant");
    }
    print(
        "contract growable ", e0, " ", e3, " ", en, " ",
        bad_zero.span.start, " ", bad_three.span.start, " ", bad_size.span.start, " ",
        a.span.start, " ", a.padding, " ", a.consumed, " ", ea, " ",
        b.span.start, " ", b.padding, " ", b.consumed, " ", eb, " ",
        z.span.start, " ", z.padding, " ", z.consumed, " ", ez, " ",
        zn.span.start, " ", zn.padding, " ", zn.consumed, " ", ezn, " ",
        child_error, " ", blocked.span.start, " ", blocked_error, " ",
        c.span.start, " ", c.padding, " ", c.consumed, " ", ec, " ",
        too_large.span.start, " ", too_large_error, " ",
        huge_alignment.span.start, " ", huge_alignment_error, " ",
        huge_size.span.start, " ", huge_size_error, " ",
        foreign.span.start, " ", foreign_error, " ", c_found, " ", checksum(c_view), " ",
        stats.capacity, " ", stats.current, " ", stats.high_water, " ",
        stats.blocked, " ", stats.allocations, " ", stats.bytes_added, " ",
        stats.invalid_ops, " -1",
    );
}

fn run_fixed_sequence(capacity: i64, operations: i64, initial_seed: i64) {
    var owner = goosemem::FixedArenaState { .. };
    let arena = goosemem::fixed_arena(owner, FIXED_BACKING[..capacity], 101);
    let root = goosemem::fixed_root_budget(arena);
    var state = initial_seed;
    var trace: i64 = 0;
    for _ in operations {
        state = next_random(state);
        let size = state % 33;
        let alignment = 1 << (state % 9);
        var reservation = goosemem::invalid_offset_reservation();
        var error = goosemem::ARENA_OK;
        if state % 3 == 0 {
            let child, child_error = goosemem::fixed_sub_budget(arena, root, state % 65);
            assert(child_error == goosemem::ARENA_OK);
            reservation, error =
                goosemem::try_fixed_reserve_offset_aligned(arena, child, size, alignment);
        } else {
            reservation, error =
                goosemem::try_fixed_reserve_offset_aligned(arena, root, size, alignment);
        }
        assert(error == goosemem::ARENA_OK || error == goosemem::ARENA_AT_CAPACITY);
        trace = trace_step(trace, reservation, error);
    }
    let stats = goosemem::fixed_stats(arena);
    print(
        "sequence fixed ", capacity, " ", operations, " ", initial_seed, " ", state, " ",
        stats.current, " ", stats.high_water, " ", stats.blocked, " ",
        stats.allocations, " ", stats.bytes_added, " ", stats.invalid_ops, " ",
        trace, " ", checksum(arena.bytes[..stats.current]),
    );
}

fn run_growable_sequence(capacity: i64, operations: i64, initial_seed: i64) {
    var arena = goosemem::ByteArena { .. };
    assert(goosemem::init_arena(arena, capacity, 101));
    let root = goosemem::root_budget(arena);
    var state = initial_seed;
    var trace: i64 = 0;
    for _ in operations {
        state = next_random(state);
        let size = state % 33;
        let alignment = 1 << (state % 9);
        var reservation = goosemem::invalid_offset_reservation();
        var error = goosemem::ARENA_OK;
        if state % 3 == 0 {
            let child, child_error = goosemem::sub_budget(arena, root, state % 65);
            assert(child_error == goosemem::ARENA_OK);
            reservation, error =
                goosemem::try_reserve_offset_aligned(arena, child, size, alignment);
        } else {
            reservation, error =
                goosemem::try_reserve_offset_aligned(arena, root, size, alignment);
        }
        assert(error == goosemem::ARENA_OK || error == goosemem::ARENA_AT_CAPACITY);
        trace = trace_step(trace, reservation, error);
    }
    let stats = goosemem::arena_stats(arena);
    print(
        "sequence growable ", capacity, " ", operations, " ", initial_seed, " ", state, " ",
        stats.current, " ", stats.high_water, " ", stats.blocked, " ",
        stats.allocations, " ", stats.bytes_added, " ", stats.invalid_ops, " ",
        trace, " ", checksum(arena.bytes),
    );
}

fn main() {
    let count = arg_count();
    guard count >= 2 else { fail_usage(); return; }
    let command = argument(1);
    if command == "layout" && count == 2 { run_layout(); }
    else if command == "contract" && count == 3 {
        let mode = argument(2);
        if mode == "fixed" { run_fixed_contract(); }
        else if mode == "growable" { run_growable_contract(); }
        else { fail_usage(); }
    } else if command == "sequence" && count == 6 {
        let mode = argument(2);
        let capacity = parse_bounded(3, 0, MAX_CAPACITY);
        let operations = parse_bounded(4, 0, MAX_OPERATIONS);
        let seed = parse_bounded(5, 1, 2147483646);
        if mode == "fixed" { run_fixed_sequence(capacity, operations, seed); }
        else if mode == "growable" { run_growable_sequence(capacity, operations, seed); }
        else { fail_usage(); }
    } else { fail_usage(); }
}
