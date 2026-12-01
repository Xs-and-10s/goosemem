import std;
import goosemem from "../..";

fn checksum(bytes: const u8[:]) -> i64 {
    var sum: i64 = 0;
    for byte in bytes { sum += byte; }
    return sum;
}

fn temporary(
    arena: goosemem::ByteArena&,
    budget: goosemem::Budget,
    prefix: const u8[:],
) -> i64 {
    let mark = goosemem::direct_mark(arena);
    let _, error = goosemem::try_append(arena, budget, "temporary");
    guard error == goosemem::ARENA_OK else { abort("append"); }
    let during = checksum(prefix);
    guard goosemem::direct_rewind(arena, mark) else { abort("rewind"); }
    return during;
}

fn main() {
    var arena = goosemem::ByteArena { .. };
    guard goosemem::init_arena(arena, 64, 1) else { abort("arena init"); }
    let budget = goosemem::root_budget(arena);
    let span, error = goosemem::try_append(arena, budget, "durable");
    guard error == goosemem::ARENA_OK else { abort("prefix append"); }
    let prefix, found = goosemem::view(arena, span);
    guard found else { abort("prefix view"); }
    let during = temporary(arena, budget, prefix);
    print(during, " ", checksum(prefix));
}
