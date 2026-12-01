import std;
import os;
import goosemem from "..";

let MAX_OPERATIONS: i64 = 10000000;
let MAX_CHUNK: i64 = 4096;
let MAX_BYTES: i64 = 67108864;

root struct DirectArena { bytes: u8[>..<] = [] }

fn fail_usage() {
    write_stderr("usage: arena_bench checked|direct OPERATIONS CHUNK\n");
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

fn checksum(bytes: const u8[:]) -> i64 {
    var sum: i64 = 0;
    for byte in bytes { sum += byte; }
    return sum;
}

fn direct_fill(arena: DirectArena&, capacity: i64, count: i64, byte: u8) -> bool {
    if count < 0 || count > capacity - arena.bytes.len { return false; }
    for _ in count { arena.bytes.push(byte); }
    return true;
}

fn run_checked(operations: i64, chunk: i64, capacity: i64) {
    var arena = goosemem::ByteArena { .. };
    guard goosemem::init_arena(arena, capacity, 1) else { abort("checked init"); }
    let budget = goosemem::root_budget(arena);
    for step in operations {
        let byte = ((step * 31) % 251) as! u8;
        let _, error = goosemem::try_fill(arena, budget, chunk, byte);
        guard error == goosemem::ARENA_OK else { abort("checked fill"); }
    }
    print("checked ", operations, " ", chunk, " ", arena.bytes.len, " ", checksum(arena.bytes));
}

fn run_direct(operations: i64, chunk: i64, capacity: i64) {
    var arena = DirectArena { .. };
    for step in operations {
        let byte = ((step * 31) % 251) as! u8;
        guard direct_fill(arena, capacity, chunk, byte) else { abort("direct fill"); }
    }
    print("direct ", operations, " ", chunk, " ", arena.bytes.len, " ", checksum(arena.bytes));
}

fn main() {
    guard arg_count() == 4 else { fail_usage(); return; }
    let mode = argument(1);
    let operations = number(2, 1, MAX_OPERATIONS);
    let chunk = number(3, 1, MAX_CHUNK);
    guard operations <= MAX_BYTES / chunk else { fail_usage(); return; }
    let capacity = operations * chunk;
    if mode == "checked" { run_checked(operations, chunk, capacity); }
    else if mode == "direct" { run_direct(operations, chunk, capacity); }
    else { fail_usage(); }
}
