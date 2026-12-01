import std;
import os;
import goosemem from "..";

let MAX_ROUNDS: i64 = 10000000;
let MAX_CHUNK: i64 = 4096;

root struct RawArena { bytes: u8[>..<] = [] }

fn fail_usage() {
    write_stderr("usage: scratch_bench raw|direct|checked ROUNDS CHUNK\n");
    exit(2);
}

fn argument(index: i64) -> u8[>..] {
    var text: u8[>..] = [];
    arg(index, text);
    return text;
}

fn number(index: i64, minimum: i64, maximum: i64) -> i64 {
    let value, ok = parse_int(argument(index));
    guard ok && value >= minimum && value <= maximum else { fail_usage(); return 0; }
    return value;
}

fn run_raw(rounds: i64, chunk: i64) {
    var arena = RawArena { .. };
    var checksum = 0;
    for round in rounds {
        let mark = arena.bytes.len;
        let byte = (round % 251) as! u8;
        for _ in chunk { arena.bytes.push(byte); }
        checksum += arena.bytes[arena.bytes.len - 1];
        arena.bytes.resize(mark);
    }
    print("raw ", rounds, " ", chunk, " ", arena.bytes.len, " ", checksum);
}

fn run_direct(rounds: i64, chunk: i64) {
    var arena = goosemem::ByteArena { .. };
    guard goosemem::init_arena(arena, chunk, 1) else { abort("direct init"); }
    let budget = goosemem::root_budget(arena);
    var checksum = 0;
    for round in rounds {
        let mark = goosemem::direct_mark(arena);
        let _, error = goosemem::try_fill(arena, budget, chunk, (round % 251) as! u8);
        guard error == goosemem::ARENA_OK else { abort("direct fill"); }
        checksum += arena.bytes[arena.bytes.len - 1];
        guard goosemem::direct_rewind(arena, mark) else { abort("direct rewind"); }
    }
    print("direct ", rounds, " ", chunk, " ", arena.bytes.len, " ", checksum);
}

fn run_checked(rounds: i64, chunk: i64) {
    var arena = goosemem::ByteArena { .. };
    var runtime = goosemem::ScratchRuntime { .. };
    guard goosemem::init_arena(arena, chunk, 1) &&
        goosemem::init_scratch(runtime, arena, 1, 2) else { abort("checked init"); }
    let budget = goosemem::root_budget(arena);
    var checksum = 0;
    for round in rounds {
        let mark, scratch_error = goosemem::begin_scratch(runtime, arena);
        guard scratch_error == goosemem::SCRATCH_OK else { abort("checked begin"); }
        let _, error = goosemem::try_fill(arena, budget, chunk, (round % 251) as! u8);
        guard error == goosemem::ARENA_OK else { abort("checked fill"); }
        checksum += arena.bytes[arena.bytes.len - 1];
        guard goosemem::reset_scratch(runtime, arena, mark) else { abort("checked reset"); }
    }
    print("checked ", rounds, " ", chunk, " ", arena.bytes.len, " ", checksum);
}

fn main() {
    guard arg_count() == 4 else { fail_usage(); return; }
    let mode = argument(1);
    let rounds = number(2, 1, MAX_ROUNDS);
    let chunk = number(3, 1, MAX_CHUNK);
    if mode == "raw" { run_raw(rounds, chunk); }
    else if mode == "direct" { run_direct(rounds, chunk); }
    else if mode == "checked" { run_checked(rounds, chunk); }
    else { fail_usage(); }
}

