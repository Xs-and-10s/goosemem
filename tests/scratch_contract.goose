import std;
import os;
import goosemem from "..";

let MAX_CAPACITY: i64 = 1000000;
let MAX_DEPTH: i64 = 64;
let MAX_OPERATIONS: i64 = 1000000;

fn fail_usage() {
    write_stderr("usage: scratch_contract contract\n");
    write_stderr("       scratch_contract sequence CAPACITY DEPTH OPERATIONS SEED\n");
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

fn run_contract() {
    var arena = goosemem::ByteArena { .. };
    var other_arena = goosemem::ByteArena { .. };
    var runtime = goosemem::ScratchRuntime { .. };
    var other_runtime = goosemem::ScratchRuntime { .. };
    guard goosemem::init_arena(arena, 16, 10) &&
        goosemem::init_arena(other_arena, 16, 11) else { abort("arena init"); }

    let bad_depth = goosemem::init_scratch(runtime, arena, -1, 100);
    let bad_identity = goosemem::init_scratch(runtime, arena, 2, 0);
    let initialized = goosemem::init_scratch(runtime, arena, 2, 100);
    let repeated = goosemem::init_scratch(runtime, arena, 2, 100);
    guard goosemem::init_scratch(other_runtime, other_arena, 2, 101) else {
        abort("other scratch init");
    }

    let budget = goosemem::root_budget(arena);
    let other_budget = goosemem::root_budget(other_arena);
    let _, base_error = goosemem::try_append(arena, budget, "abc");
    guard base_error == goosemem::ARENA_OK else { abort("base append"); }

    let direct = goosemem::direct_mark(arena);
    let _, direct_fill = goosemem::try_fill(arena, budget, 2, 120);
    let direct_ok = goosemem::direct_rewind(arena, direct);

    let guarded_direct = goosemem::direct_mark(arena);
    let outer, outer_error = goosemem::begin_scratch(runtime, arena);
    let direct_while_checked = goosemem::direct_rewind(arena, guarded_direct);
    let _, outer_fill = goosemem::try_fill(arena, budget, 4, 65);
    let inner, inner_error = goosemem::begin_scratch(runtime, arena);
    let _, inner_fill = goosemem::try_fill(arena, budget, 3, 66);
    let outer_first = goosemem::reset_scratch(runtime, arena, outer);
    let inner_commit = goosemem::commit_scratch(runtime, arena, inner);
    let outer_reset = goosemem::reset_scratch(runtime, arena, outer);
    let stale_inner = goosemem::reset_scratch(runtime, arena, inner);

    let depth_one, depth_one_error = goosemem::begin_scratch(runtime, arena);
    let depth_two, depth_two_error = goosemem::begin_scratch(runtime, arena);
    let depth_three, depth_three_error = goosemem::begin_scratch(runtime, arena);
    let depth_two_commit = goosemem::commit_scratch(runtime, arena, depth_two);
    let depth_one_reset = goosemem::reset_scratch(runtime, arena, depth_one);

    let foreign_begin, foreign_begin_error = goosemem::begin_scratch(runtime, other_arena);
    let foreign_mark, foreign_mark_error = goosemem::begin_scratch(other_runtime, other_arena);
    let foreign_end = goosemem::reset_scratch(runtime, arena, foreign_mark);
    let foreign_cleanup = goosemem::reset_scratch(other_runtime, other_arena, foreign_mark);
    runtime.next_serial = goosemem::MAX_SERIAL;
    let exhausted, exhausted_error = goosemem::begin_scratch(runtime, arena);

    let arena_stats = goosemem::arena_stats(arena);
    let stats = goosemem::scratch_stats(runtime);
    guard goosemem::arena_shape_valid(arena) &&
        goosemem::scratch_shape_valid(runtime, arena) &&
        goosemem::scratch_shape_valid(other_runtime, other_arena) else {
        abort("contract invariant");
    }

    print(
        "contract ", bad_depth, " ", bad_identity, " ", initialized, " ", repeated, " ",
        direct.length, " ", direct_fill, " ", direct_ok, " ", outer_error, " ",
        direct_while_checked, " ", outer_fill, " ", inner_error, " ", inner_fill, " ",
        outer_first, " ", inner_commit, " ", outer_reset, " ", stale_inner, " ",
        depth_one_error, " ", depth_two_error, " ", depth_three.valid, " ",
        depth_three_error, " ", depth_two_commit, " ", depth_one_reset, " ",
        foreign_begin.valid, " ", foreign_begin_error, " ", foreign_mark_error, " ",
        foreign_end, " ", foreign_cleanup, " ", exhausted.valid, " ", exhausted_error, " ",
        arena_stats.current, " ", arena_stats.high_water, " ", arena_stats.invalid_ops, " ",
        arena_stats.rewinds, " ", arena_stats.bytes_rewound, " ", checksum(arena.bytes), " ",
        stats.depth_capacity, " ", stats.current_depth, " ", stats.peak_depth, " ",
        stats.blocked, " ", stats.scopes, " ", stats.rollbacks, " ", stats.commits, " ",
        stats.invalid_ops, " ", stats.bytes_rewound, " ", other_budget.ceiling,
    );
}

fn run_sequence(capacity: i64, max_depth: i64, operations: i64, initial_seed: i64) {
    var arena = goosemem::ByteArena { .. };
    var runtime = goosemem::ScratchRuntime { .. };
    var marks: goosemem::ScratchMark[>..<] = [];
    guard goosemem::init_arena(arena, capacity, 201) &&
        goosemem::init_scratch(runtime, arena, max_depth, 301) else {
        abort("sequence init");
    }
    let budget = goosemem::root_budget(arena);
    var state = initial_seed;

    for _ in operations {
        state = next_random(state);
        let action = state % 6;
        if action == 0 {
            let mark, error = goosemem::begin_scratch(runtime, arena);
            if error == goosemem::SCRATCH_OK { marks.push(mark); }
            else { guard error == goosemem::SCRATCH_AT_DEPTH else { abort("begin error"); } }
        } else if action == 1 {
            let count = state % 11;
            let _, error = goosemem::try_fill(arena, budget, count, (state % 251) as! u8);
            guard error == goosemem::ARENA_OK || error == goosemem::ARENA_AT_CAPACITY else {
                abort("fill error");
            }
        } else if action == 2 {
            if marks.len > 0 {
                let mark = marks.pop();
                guard goosemem::reset_scratch(runtime, arena, mark) else { abort("reset top"); }
            } else {
                guard !goosemem::reset_scratch(
                    runtime, arena, goosemem::invalid_scratch_mark()
                ) else { abort("invalid reset"); }
            }
        } else if action == 3 {
            if marks.len > 0 {
                let mark = marks.pop();
                guard goosemem::commit_scratch(runtime, arena, mark) else { abort("commit top"); }
            } else {
                guard !goosemem::commit_scratch(
                    runtime, arena, goosemem::invalid_scratch_mark()
                ) else { abort("invalid commit"); }
            }
        } else if action == 4 {
            var mark = goosemem::invalid_scratch_mark();
            if marks.len >= 2 { mark = marks[marks.len - 2]; }
            guard !goosemem::reset_scratch(runtime, arena, mark) else {
                abort("out-of-order reset");
            }
        } else {
            let mark = goosemem::direct_mark(arena);
            if marks.len == 0 {
                let count = state % 5;
                let _, error = goosemem::try_fill(
                    arena, budget, count, (state % 251) as! u8
                );
                guard error == goosemem::ARENA_OK ||
                    error == goosemem::ARENA_AT_CAPACITY else { abort("direct fill"); }
                guard goosemem::direct_rewind(arena, mark) else { abort("direct rewind"); }
            } else {
                guard !goosemem::direct_rewind(arena, mark) else {
                    abort("mixed-mode rewind");
                }
            }
        }
    }

    let arena_stats = goosemem::arena_stats(arena);
    let stats = goosemem::scratch_stats(runtime);
    guard goosemem::arena_shape_valid(arena) &&
        goosemem::scratch_shape_valid(runtime, arena) &&
        marks.len == stats.current_depth else { abort("sequence invariant"); }
    print(
        "sequence ", capacity, " ", max_depth, " ", operations, " ", initial_seed, " ",
        state, " ", arena_stats.current, " ", arena_stats.high_water, " ",
        arena_stats.blocked, " ", arena_stats.allocations, " ",
        arena_stats.bytes_added, " ", arena_stats.invalid_ops, " ",
        arena_stats.rewinds, " ", arena_stats.bytes_rewound, " ",
        stats.current_depth, " ", stats.peak_depth, " ", stats.blocked, " ",
        stats.scopes, " ", stats.rollbacks, " ", stats.commits, " ",
        stats.invalid_ops, " ", stats.bytes_rewound, " ", checksum(arena.bytes), " ",
        marks.len,
    );
}

fn main() {
    let count = arg_count();
    guard count >= 2 else { fail_usage(); return; }
    let mode = argument(1);
    if mode == "contract" && count == 2 { run_contract(); }
    else if mode == "sequence" && count == 6 {
        run_sequence(
            parse_bounded(2, 0, MAX_CAPACITY),
            parse_bounded(3, 0, MAX_DEPTH),
            parse_bounded(4, 0, MAX_OPERATIONS),
            parse_bounded(5, 1, 2147483646),
        );
    } else { fail_usage(); }
}
