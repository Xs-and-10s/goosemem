import std;
import os;
import goosemem from "..";

let MAX_OPERATIONS: i64 = 10000000;
let MAX_CHUNK: i64 = 4096;
let MAX_BYTES: i64 = 67108864;

var FIXED_BACKING: u8[67108864] = [0; 67108864];

fn fail_usage() {
    write_stderr("usage: fixed_bench fixed|growable|raw-fixed OPERATIONS CHUNK\n");
    exit(2);
}

fn argument(index: i64) -> u8[>..] {
    var text: u8[>..] = [];
    arg(index, text);
    return text;
}

fn number(index: i64, minimum: i64, maximum: i64) -> i64 {
    let value, ok = parse_int(argument(index));
    guard ok && value >= minimum && value <= maximum else {
        fail_usage();
        return 0;
    }
    return value;
}

fn checksum(bytes: const u8[:]) -> i64 {
    var sum: i64 = 0;
    for byte in bytes { sum += byte; }
    return sum;
}

fn run_fixed(operations: i64, chunk: i64, capacity: i64) {
    var state = goosemem::FixedArenaState { .. };
    let arena = goosemem::fixed_arena(state, FIXED_BACKING[..capacity], 1);
    let budget = goosemem::fixed_root_budget(arena);
    for step in operations {
        let byte = ((step * 31) % 251) as! u8;
        let _, error = goosemem::try_fixed_fill(arena, budget, chunk, byte);
        guard error == goosemem::ARENA_OK else { abort("fixed fill"); }
    }
    print(
        "fixed ", operations, " ", chunk, " ", goosemem::fixed_used(arena), " ",
        checksum(arena.bytes[..goosemem::fixed_used(arena)]),
    );
}

fn run_growable(operations: i64, chunk: i64, capacity: i64) {
    var arena = goosemem::ByteArena { .. };
    guard goosemem::init_arena(arena, capacity, 1) else { abort("growable init"); }
    let budget = goosemem::root_budget(arena);
    for step in operations {
        let byte = ((step * 31) % 251) as! u8;
        let _, error = goosemem::try_fill(arena, budget, chunk, byte);
        guard error == goosemem::ARENA_OK else { abort("growable fill"); }
    }
    print(
        "growable ", operations, " ", chunk, " ", arena.bytes.len, " ",
        checksum(arena.bytes),
    );
}

fn run_raw_fixed(operations: i64, chunk: i64, capacity: i64) {
    var used: i64 = 0;
    for step in operations {
        let byte = ((step * 31) % 251) as! u8;
        guard chunk <= capacity - used else { abort("raw fixed fill"); }
        for index in chunk { FIXED_BACKING[used + index] = byte; }
        used += chunk;
    }
    print(
        "raw-fixed ", operations, " ", chunk, " ", used, " ",
        checksum(FIXED_BACKING[..used]),
    );
}

fn main() {
    guard arg_count() == 4 else { fail_usage(); return; }
    let mode = argument(1);
    let operations = number(2, 1, MAX_OPERATIONS);
    let chunk = number(3, 1, MAX_CHUNK);
    guard operations <= MAX_BYTES / chunk else { fail_usage(); return; }
    let capacity = operations * chunk;
    if mode == "fixed" { run_fixed(operations, chunk, capacity); }
    else if mode == "growable" { run_growable(operations, chunk, capacity); }
    else if mode == "raw-fixed" { run_raw_fixed(operations, chunk, capacity); }
    else { fail_usage(); }
}
