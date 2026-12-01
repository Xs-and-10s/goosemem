import std;
import os;
import goosemem from "..";

let MAX_CAPACITY: i64 = 1000000;
let MAX_OPERATIONS: i64 = 1000000;

fn fail_usage() {
    write_stderr("usage: arena_contract contract\n");
    write_stderr("       arena_contract sequence CAPACITY OPERATIONS SEED\n");
    exit(2);
}

fn argument(index: i64) -> u8[>..] {
    var text: u8[>..] = [];
    arg(index, text);
    return text;
}

fn parse_bounded(index: i64, minimum: i64, maximum: i64) -> i64 {
    let value, ok = parse_int(argument(index));
    guard ok && value >= minimum && value <= maximum else { fail_usage(); return 0; }
    return value;
}

fn next_random(state: i64) -> i64 { return (state * 48271) % 2147483647; }

fn checksum(bytes: const u8[:]) -> i64 {
    var sum: i64 = 0;
    for byte in bytes { sum += byte; }
    return sum;
}

fn audit(arena: goosemem::ByteArena&) -> bool {
    let stats = goosemem::arena_stats(arena);
    return goosemem::arena_shape_valid(arena) &&
        stats.current == arena.bytes.len && stats.capacity == arena.max_bytes &&
        stats.current <= stats.high_water && stats.high_water <= stats.capacity &&
        stats.bytes_added == stats.current;
}

fn run_contract() {
    var arena = goosemem::ByteArena { .. };
    var other = goosemem::ByteArena { .. };
    let bad_size = goosemem::init_arena(arena, -1, 11);
    let bad_identity = goosemem::init_arena(arena, 12, 0);
    let initialized = goosemem::init_arena(arena, 12, 11);
    let repeated = goosemem::init_arena(arena, 12, 11);
    guard goosemem::init_arena(other, 12, 12) else { abort("other init"); }

    let root = goosemem::root_budget(arena);
    let hello, he = goosemem::try_append(arena, root, "hello");
    let child, ce = goosemem::sub_budget(arena, root, 3);
    let fill, fe = goosemem::try_fill(arena, child, 3, 33);
    let blocked, be = goosemem::try_push(arena, child, 44);
    let before_foreign = checksum(other.bytes);
    let foreign, foreign_error = goosemem::try_fill(other, child, 1, 99);
    let invalid_child, invalid_child_error = goosemem::sub_budget(arena, root, -1);
    let negative, negative_error = goosemem::try_fill(arena, root, -1, 1);
    let zero, zero_error = goosemem::try_fill(arena, root, 0, 7);
    let suffix, suffix_error = goosemem::try_append(arena, root, "four");
    let expired, expired_error = goosemem::try_fill(arena, child, 0, 1);
    let too_large, too_large_error = goosemem::try_fill(arena, root, 1, 1);

    let hello_view, hello_ok = goosemem::view(arena, hello);
    let bad_view, bad_view_ok = goosemem::view(arena, goosemem::invalid_span());
    let stats = goosemem::arena_stats(arena);
    let other_stats = goosemem::arena_stats(other);
    guard audit(arena) && audit(other) else { abort("arena invariant"); }
    guard checksum(other.bytes) == before_foreign else { abort("foreign mutation"); }

    print(
        "contract ", bad_size, " ", bad_identity, " ", initialized, " ", repeated, " ",
        hello.start, " ", hello.len, " ", he, " ", ce, " ",
        fill.start, " ", fill.len, " ", fe, " ", blocked.start, " ", be, " ",
        foreign.start, " ", foreign_error, " ", invalid_child.identity, " ",
        invalid_child_error, " ", negative.start, " ", negative_error, " ",
        zero.start, " ", zero.len, " ", zero_error, " ",
        suffix.start, " ", suffix.len, " ", suffix_error, " ",
        expired.start, " ", expired_error, " ",
        too_large.start, " ", too_large_error, " ", hello_ok, " ",
        checksum(hello_view), " ", bad_view_ok, " ", bad_view.len, " ",
        stats.capacity, " ", stats.current, " ", stats.high_water, " ",
        stats.blocked, " ", stats.allocations, " ", stats.bytes_added, " ",
        stats.invalid_ops, " ", other_stats.blocked, " ", other_stats.invalid_ops,
    );
}

fn run_sequence(capacity: i64, operations: i64, initial_seed: i64) {
    var arena = goosemem::ByteArena { .. };
    guard goosemem::init_arena(arena, capacity, 101) else { abort("sequence init"); }
    let root = goosemem::root_budget(arena);
    var state = initial_seed;
    for _ in operations {
        state = next_random(state);
        let count = state % 17;
        let byte = (state % 251) as! u8;
        if state % 3 == 0 {
            let child, error = goosemem::sub_budget(arena, root, state % 9);
            guard error == goosemem::ARENA_OK else { abort("child budget"); }
            let _, fill_error = goosemem::try_fill(arena, child, count, byte);
            guard fill_error == goosemem::ARENA_OK ||
                fill_error == goosemem::ARENA_AT_CAPACITY else { abort("child fill"); }
        } else {
            let _, fill_error = goosemem::try_fill(arena, root, count, byte);
            guard fill_error == goosemem::ARENA_OK ||
                fill_error == goosemem::ARENA_AT_CAPACITY else { abort("root fill"); }
        }
    }
    let stats = goosemem::arena_stats(arena);
    guard audit(arena) else { abort("sequence invariant"); }
    print(
        "sequence ", capacity, " ", operations, " ", initial_seed, " ", state, " ",
        stats.current, " ", stats.high_water, " ", stats.blocked, " ",
        stats.allocations, " ", stats.bytes_added, " ", stats.invalid_ops, " ",
        checksum(arena.bytes),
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
