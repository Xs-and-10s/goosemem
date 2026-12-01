import std;
import goosemem from "..";

fn checksum(bytes: const u8[:]) -> i64 {
    var sum: i64 = 0;
    for byte in bytes { sum += byte; }
    return sum;
}

// The temporary suffix is always rewound before return. A numeric span crosses
// the helper call; the slice is resolved only after the possible shrink.
fn use_temporary(
    arena: goosemem::ByteArena&,
    budget: goosemem::Budget,
) -> i64 {
    let mark = goosemem::direct_mark(arena);
    let _, error = goosemem::try_append(arena, budget, " temporary");
    guard error == goosemem::ARENA_OK else { abort("temporary append"); }
    let during = checksum(arena.bytes[mark.length..]);
    guard goosemem::direct_rewind(arena, mark) else { abort("temporary rewind"); }
    return during;
}

fn main() {
    var arena = goosemem::ByteArena { .. };
    guard goosemem::init_arena(arena, 64, 1) else { abort("arena init"); }
    let budget = goosemem::root_budget(arena);
    let prefix_span, error = goosemem::try_append(arena, budget, "durable");
    guard error == goosemem::ARENA_OK else { abort("prefix append"); }
    let during = use_temporary(arena, budget);
    let prefix, found = goosemem::view(arena, prefix_span);
    guard found else { abort("prefix view"); }
    let after = checksum(prefix);
    print("borrow ", during, " ", after, " ", goosemem::used(arena));
}

