import std;
import os;
import goosemem from "..";

let MAX_CAPACITY: i64 = 2048;
let MAX_OPERATIONS: i64 = 1000000;

var CONTRACT_A: u8[32] = [0; 32];
var CONTRACT_B: u8[32] = [0; 32];
var SEQUENCE_BACKING: u8[2048] = [0; 2048];

fn fail_usage() {
    write_stderr("usage: fixed_contract contract\n");
    write_stderr("       fixed_contract sequence CAPACITY OPERATIONS SEED\n");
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

fn audit(arena: goosemem::FixedArena) -> bool {
    let stats = goosemem::fixed_stats(arena);
    return goosemem::fixed_shape_valid(arena) &&
        stats.current == goosemem::fixed_used(arena) &&
        stats.capacity == arena.bytes.len &&
        stats.current <= stats.high_water && stats.high_water <= stats.capacity &&
        stats.bytes_added >= stats.current;
}

fn run_contract() {
    var state = goosemem::FixedArenaState { .. };
    var other_state = goosemem::FixedArenaState { .. };
    let arena = goosemem::fixed_arena(state, CONTRACT_A[..12], 11);
    let other = goosemem::fixed_arena(other_state, CONTRACT_B[..12], 12);

    let root = goosemem::fixed_root_budget(arena);
    let hello, he = goosemem::try_fixed_append(arena, root, "hello");
    let child, ce = goosemem::fixed_sub_budget(arena, root, 3);
    let fill, fe = goosemem::try_fixed_fill(arena, child, 3, 33);
    let blocked, be = goosemem::try_fixed_push(arena, child, 44);
    let before_foreign = checksum(other.bytes);
    let foreign, foreign_error = goosemem::try_fixed_fill(other, child, 1, 99);
    let invalid_child, invalid_child_error =
        goosemem::fixed_sub_budget(arena, root, -1);
    let negative, negative_error = goosemem::try_fixed_fill(arena, root, -1, 1);
    let zero, zero_error = goosemem::try_fixed_fill(arena, root, 0, 7);
    let mark = goosemem::fixed_mark(arena);
    let suffix, suffix_error = goosemem::try_fixed_append(arena, root, "four");

    // A prefix view can cross fixed_rewind because the physical backing never
    // shrinks. Its logical contents remain in range as well.
    let hello_view, hello_ok = goosemem::fixed_view(arena, hello);
    let rewound = goosemem::fixed_rewind(arena, mark);
    let prefix_after_rewind = checksum(hello_view);
    let _, suffix_after_rewind = goosemem::fixed_view(arena, suffix);
    let replacement, replacement_error =
        goosemem::try_fixed_fill(arena, root, 4, 9);
    let wrong_rewind = goosemem::fixed_rewind(
        arena,
        goosemem::DirectMark { identity: 99, length: 0 },
    );
    let bad_view, bad_view_ok =
        goosemem::fixed_view(arena, goosemem::invalid_span());

    let stats = goosemem::fixed_stats(arena);
    let other_stats = goosemem::fixed_stats(other);
    guard audit(arena) && audit(other) else { abort("fixed invariant"); }
    guard checksum(other.bytes) == before_foreign else { abort("foreign mutation"); }

    print(
        "contract ", arena.bytes.len, " ", goosemem::fixed_remaining(arena), " ",
        hello.start, " ", hello.len, " ", he, " ", ce, " ",
        fill.start, " ", fill.len, " ", fe, " ", blocked.start, " ", be, " ",
        foreign.start, " ", foreign_error, " ", invalid_child.identity, " ",
        invalid_child_error, " ", negative.start, " ", negative_error, " ",
        zero.start, " ", zero.len, " ", zero_error, " ",
        suffix.start, " ", suffix.len, " ", suffix_error, " ",
        hello_ok, " ", prefix_after_rewind, " ", rewound, " ",
        suffix_after_rewind, " ", replacement.start, " ", replacement.len, " ",
        replacement_error, " ", wrong_rewind, " ", bad_view_ok, " ", bad_view.len, " ",
        stats.capacity, " ", stats.current, " ", stats.high_water, " ",
        stats.blocked, " ", stats.allocations, " ", stats.bytes_added, " ",
        stats.invalid_ops, " ", stats.rewinds, " ", stats.bytes_rewound, " ",
        other_stats.blocked, " ", other_stats.invalid_ops,
    );
}

fn run_sequence(capacity: i64, operations: i64, initial_seed: i64) {
    var state_owner = goosemem::FixedArenaState { .. };
    let arena = goosemem::fixed_arena(
        state_owner,
        SEQUENCE_BACKING[..capacity],
        101,
    );
    let root = goosemem::fixed_root_budget(arena);
    var state = initial_seed;
    for _ in operations {
        state = next_random(state);
        let count = state % 17;
        let byte = (state % 251) as! u8;
        if state % 3 == 0 {
            let child, error = goosemem::fixed_sub_budget(arena, root, state % 9);
            guard error == goosemem::ARENA_OK else { abort("child budget"); }
            let _, fill_error = goosemem::try_fixed_fill(arena, child, count, byte);
            guard fill_error == goosemem::ARENA_OK ||
                fill_error == goosemem::ARENA_AT_CAPACITY else {
                abort("child fill");
            }
        } else {
            let _, fill_error = goosemem::try_fixed_fill(arena, root, count, byte);
            guard fill_error == goosemem::ARENA_OK ||
                fill_error == goosemem::ARENA_AT_CAPACITY else {
                abort("root fill");
            }
        }
    }
    let stats = goosemem::fixed_stats(arena);
    guard audit(arena) else { abort("sequence invariant"); }
    print(
        "sequence ", capacity, " ", operations, " ", initial_seed, " ", state, " ",
        stats.current, " ", stats.high_water, " ", stats.blocked, " ",
        stats.allocations, " ", stats.bytes_added, " ", stats.invalid_ops, " ",
        checksum(arena.bytes[..stats.current]),
    );
}

fn main() {
    let count = arg_count();
    guard count >= 2 else { fail_usage(); return; }
    let mode = argument(1);
    if mode == "contract" && count == 2 { run_contract(); }
    else if mode == "sequence" && count == 5 {
        run_sequence(
            parse_bounded(2, 0, MAX_CAPACITY),
            parse_bounded(3, 0, MAX_OPERATIONS),
            parse_bounded(4, 1, 2147483646),
        );
    } else { fail_usage(); }
}
