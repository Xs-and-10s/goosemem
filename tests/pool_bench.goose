import std;
import os;
import slot_pool;
import goosemem from "..";

let MAX_ITEMS: i64 = 2000000;
let MAX_ROUNDS: i64 = 100000;

struct Node { value: i64, generation: i64, pad0: i64, pad1: i64 }

fn fail_usage() {
    write_stderr("usage: pool_bench bounded|stdlib ITEMS ROUNDS\n");
    exit(2);
}

fn argument(index: i64) -> u8[>..] { var text: u8[>..] = []; arg(index, text); return text; }

fn number(index: i64, minimum: i64, maximum: i64) -> i64 {
    let value, ok = parse_int(argument(index));
    guard ok && value >= minimum && value <= maximum else { fail_usage(); return 0; }
    return value;
}

fn node(index: i64, generation: i64) -> Node {
    return Node { value: index * 3 + generation, generation: generation, pad0: index, pad1: 7 };
}

fn checksum(value: Node) -> i64 {
    return value.value + value.generation + value.pad0 + value.pad1;
}

fn run_bounded(items: i64, rounds: i64) {
    var pool = goosemem::Pool<Node> { .. };
    guard goosemem::init(pool, items) else { abort("bounded init"); }
    var handles: goosemem::Handle[>..<] = [];
    for i in items {
        let handle, error = goosemem::try_insert(pool, node(i, 0));
        guard error == goosemem::POOL_OK else { abort("bounded initial insert"); }
        handles.push(handle);
    }
    for round in rounds {
        for i in items { if i % 2 == 0 { guard goosemem::try_remove(pool, handles[i]) else { abort("bounded remove"); } } }
        for i in items {
            if i % 2 == 0 {
                let handle, error = goosemem::try_insert(pool, node(i, round + 1));
                guard error == goosemem::POOL_OK else { abort("bounded reinsert"); }
                handles[i] = handle;
            }
        }
    }
    var sum = 0;
    for handle in handles {
        let value = goosemem::get(pool, handle);
        guard value else { abort("bounded get"); }
        sum += checksum(value);
    }
    print("bounded ", items, " ", rounds, " ", pool.items.len, " ", pool.live_count, " ", sum);
}

fn run_stdlib(items: i64, rounds: i64) {
    var pool = slot_pool<Node> { .. };
    var handles: i64[>..<] = [];
    for i in items { handles.push(pool.alloc_index(node(i, 0))); }
    for round in rounds {
        for i in items { if i % 2 == 0 { pool.free(handles[i]); } }
        for i in items { if i % 2 == 0 { handles[i] = pool.alloc_index(node(i, round + 1)); } }
    }
    var sum = 0;
    for handle in handles { sum += checksum(pool.items[handle]); }
    print("stdlib ", items, " ", rounds, " ", pool.items.len, " ", handles.len, " ", sum);
}

fn main() {
    guard arg_count() == 4 else { fail_usage(); return; }
    let mode = argument(1);
    let items = number(2, 0, MAX_ITEMS);
    let rounds = number(3, 0, MAX_ROUNDS);
    if mode == "bounded" { run_bounded(items, rounds); }
    else if mode == "stdlib" { run_stdlib(items, rounds); }
    else { fail_usage(); }
}
