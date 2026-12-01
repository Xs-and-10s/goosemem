import std;
import os;
import goosemem from "..";

let MAX_CAPACITY: i64 = 100000;
let MAX_OPERATIONS: i64 = 1000000;

struct Item { value: i64, tag: i64 }
struct Pair { left: i32, right: i32 }

fn fail_usage() {
    write_stderr("usage: pool_contract contract\n");
    write_stderr("       pool_contract serial-exhaustion\n");
    write_stderr("       pool_contract generic\n");
    write_stderr("       pool_contract churn CAPACITY OPERATIONS SEED\n");
    exit(2);
}

fn argument(index: i64) -> u8[>..] {
    var text: u8[>..] = [];
    arg(index, text);
    return text;
}

fn parse_bounded(index: i64, minimum: i64, maximum: i64) -> i64 {
    let text = argument(index);
    let value, ok = parse_int(text);
    guard ok && value >= minimum && value <= maximum else { fail_usage(); return 0; }
    return value;
}

fn next_random(state: i64) -> i64 {
    return (state * 48271) % 2147483647;
}

fn audit(pool: goosemem::Pool<Item>&) -> bool {
    if !goosemem::shape_valid(pool) { return false; }
    var live = 0;
    for serial in pool.serials { if serial > 0 { live += 1; } }
    if live != pool.live_count || pool.free_slots.len != pool.items.len - live { return false; }
    for i in pool.free_slots.len {
        let slot = pool.free_slots[i];
        if slot < 0 || slot >= pool.items.len || pool.serials[slot] >= 0 { return false; }
        for j in i { if pool.free_slots[j] == slot { return false; } }
    }
    for slot in pool.items.len {
        var appearances = 0;
        for free_slot in pool.free_slots { if free_slot == slot { appearances += 1; } }
        if pool.serials[slot] > 0 && appearances != 0 { return false; }
        if pool.serials[slot] < 0 && appearances != 1 { return false; }
        if pool.serials[slot] == 0 { return false; }
    }
    return true;
}

fn run_contract() {
    var pool = goosemem::Pool<Item> { .. };
    let bad_init = goosemem::init(pool, -1);
    let initialized = goosemem::init(pool, 2);
    let repeated_init = goosemem::init(pool, 2);

    let a, ae = goosemem::try_insert(pool, Item { value: 10, tag: 100 });
    let b, be = goosemem::try_insert(pool, Item { value: 20, tag: 200 });
    let blocked, ce = goosemem::try_insert(pool, Item { value: 30, tag: 300 });
    guard ae == goosemem::POOL_OK && be == goosemem::POOL_OK &&
        ce == goosemem::POOL_AT_CAPACITY else { abort("contract insert result"); }
    guard goosemem::try_remove(pool, a) else { abort("contract remove"); }
    let replacement, re = goosemem::try_insert(pool, Item { value: 40, tag: 400 });
    guard re == goosemem::POOL_OK else { abort("contract replacement"); }
    let stale_removed = goosemem::try_remove(pool, a);
    let current = goosemem::get(pool, replacement);
    guard current else { abort("contract current missing"); }
    let stats = goosemem::stats(pool);
    guard audit(pool) else { abort("contract invariant"); }

    print(
        "contract ", bad_init, " ", initialized, " ", repeated_init, " ",
        a.slot, " ", a.serial, " ", b.slot, " ", b.serial, " ",
        blocked.slot, " ", ce, " ", replacement.slot, " ", replacement.serial, " ",
        stale_removed, " ", goosemem::resolves(pool, replacement), " ", current.value, " ",
        stats.capacity, " ", stats.slots, " ", stats.live, " ", stats.live_high_water, " ",
        stats.blocked, " ", stats.allocations, " ", stats.releases, " ", stats.stale_ops,
    );
}

fn run_serial_exhaustion() {
    var pool = goosemem::Pool<Item> { .. };
    guard goosemem::init(pool, 1) else { abort("serial init"); }
    let first, error = goosemem::try_insert(pool, Item { value: 1, tag: 1 });
    guard error == goosemem::POOL_OK && goosemem::try_remove(pool, first) else {
        abort("serial setup");
    }
    pool.serials[0] = -goosemem::MAX_SERIAL;
    let replacement, blocked = goosemem::try_insert(pool, Item { value: 2, tag: 2 });
    let stale_removed = goosemem::try_remove(pool, first);
    let stats = goosemem::stats(pool);
    guard audit(pool) else { abort("serial invariant"); }
    print(
        "serial-exhaustion ", replacement.slot, " ", replacement.serial, " ", blocked, " ",
        stale_removed, " ", stats.slots, " ", stats.live, " ", stats.live_high_water, " ",
        stats.blocked, " ", stats.allocations, " ", stats.releases, " ", stats.stale_ops,
    );
}

fn run_generic() {
    var items = goosemem::Pool<Item> { .. };
    var pairs = goosemem::Pool<Pair> { .. };
    guard goosemem::init(items, 1) && goosemem::init(pairs, 2) else { abort("generic init"); }
    let item, ie = goosemem::try_insert(items, Item { value: 7, tag: 11 });
    let pair, pe = goosemem::try_insert(pairs, Pair { left: 13, right: 17 });
    let iv = goosemem::get(items, item);
    let pv = goosemem::get(pairs, pair);
    guard ie == 0 && pe == 0 && iv && pv else { abort("generic insert"); }
    print("generic ", iv.value, " ", iv.tag, " ", pv.left, " ", pv.right);
}

fn run_churn(capacity: i64, operations: i64, initial_seed: i64) {
    var pool = goosemem::Pool<Item> { .. };
    guard goosemem::init(pool, capacity) else { abort("churn init"); }
    var handles: goosemem::Handle[>..<] = [];
    var state = initial_seed;

    for step in operations {
        state = next_random(state);
        if handles.len > 0 && state % 4 == 0 {
            let index = state % handles.len;
            let old = handles[index];
            guard goosemem::try_remove(pool, old) else { abort("churn live remove failed"); }
            let moved = handles.pop();
            if index < handles.len { handles[index] = moved; }
            if step % 11 == 0 {
                guard !goosemem::try_remove(pool, old) else { abort("churn stale remove succeeded"); }
            }
        } else {
            let value = step * 17 + state % 997;
            let handle, error = goosemem::try_insert(pool, Item { value: value, tag: step });
            if error == goosemem::POOL_OK { handles.push(handle); }
            else { guard error == goosemem::POOL_AT_CAPACITY else { abort("churn unexpected error"); } }
        }
    }

    var checksum = 0;
    for handle in handles {
        let item = goosemem::get(pool, handle);
        guard item else { abort("churn live handle missing"); }
        checksum += item.value * 3 + item.tag * 5 + handle.slot * 7 + handle.serial * 11;
    }
    let stats = goosemem::stats(pool);
    guard handles.len == stats.live && audit(pool) else { abort("churn invariant"); }
    print(
        "churn ", capacity, " ", operations, " ", initial_seed, " ", state, " ",
        stats.slots, " ", stats.live, " ", stats.live_high_water, " ", stats.blocked, " ",
        stats.allocations, " ", stats.releases, " ", stats.stale_ops, " ", checksum,
    );
}

fn main() {
    let count = arg_count();
    guard count >= 2 else { fail_usage(); return; }
    let mode = argument(1);
    if mode == "contract" && count == 2 { run_contract(); }
    else if mode == "serial-exhaustion" && count == 2 { run_serial_exhaustion(); }
    else if mode == "generic" && count == 2 { run_generic(); }
    else if mode == "churn" && count == 5 {
        run_churn(
            parse_bounded(2, 0, MAX_CAPACITY),
            parse_bounded(3, 0, MAX_OPERATIONS),
            parse_bounded(4, 1, 2147483646),
        );
    } else { fail_usage(); }
}
