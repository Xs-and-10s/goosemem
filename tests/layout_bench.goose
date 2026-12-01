import std;
import os;
import goosemem from "..";

let MAX_OPERATIONS: i64 = 10000000;
let MAX_SIZE:       i64 = 4096;
let MAX_BYTES:      i64 = 67108864;

var BACKING: u8[67108864] = [165; 67108864];

fn fail_usage() {
    write_stderr("usage: layout_bench aligned|fill|manual OPERATIONS SIZE ALIGNMENT\n");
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

fn run_aligned(operations: i64, size: i64, alignment: i64, capacity: i64) {
    var state = goosemem::FixedArenaState { .. };
    let arena = goosemem::fixed_arena(state, BACKING[..capacity], 1);
    let budget = goosemem::fixed_root_budget(arena);
    for _ in operations {
        let _, error =
            goosemem::try_fixed_reserve_offset_aligned(arena, budget, size, alignment);
        guard error == goosemem::ARENA_OK else { abort("aligned reserve"); }
    }
    let used = goosemem::fixed_used(arena);
    print("aligned ", used, " ", checksum(arena.bytes[..used]));
}

fn run_fill(operations: i64, size: i64, capacity: i64) {
    var state = goosemem::FixedArenaState { .. };
    let arena = goosemem::fixed_arena(state, BACKING[..capacity], 1);
    let budget = goosemem::fixed_root_budget(arena);
    for _ in operations {
        let _, error = goosemem::try_fixed_fill(arena, budget, size, 0);
        guard error == goosemem::ARENA_OK else { abort("fill"); }
    }
    let used = goosemem::fixed_used(arena);
    print("fill ", used, " ", checksum(arena.bytes[..used]));
}

fn run_manual(operations: i64, size: i64, alignment: i64, capacity: i64) {
    var used: i64 = 0;
    for _ in operations {
        let remainder = used % alignment;
        let padding = if remainder == 0 { 0 } else { alignment - remainder };
        guard padding <= capacity - used && size <= capacity - used - padding else {
            abort("manual reserve");
        }
        let consumed = padding + size;
        for index in consumed { BACKING[used + index] = 0; }
        used += consumed;
    }
    print("manual ", used, " ", checksum(BACKING[..used]));
}

fn main() {
    guard arg_count() == 5 else { fail_usage(); return; }
    let mode = argument(1);
    let operations = number(2, 1, MAX_OPERATIONS);
    let size = number(3, 1, MAX_SIZE);
    let alignment = number(4, 1, MAX_BYTES);
    guard goosemem::valid_offset_alignment(alignment) else { fail_usage(); return; }
    guard operations <= MAX_BYTES / (size + alignment - 1) else {
        fail_usage();
        return;
    }
    let capacity = operations * (size + alignment - 1);
    if mode == "aligned" { run_aligned(operations, size, alignment, capacity); }
    else if mode == "fill" && size % alignment == 0 {
        run_fill(operations, size, capacity);
    } else if mode == "manual" { run_manual(operations, size, alignment, capacity); }
    else { fail_usage(); }
}
