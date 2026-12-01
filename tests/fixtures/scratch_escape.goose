import std;
import goosemem from "../..";

// Expected compile failure: the returned slice would outlive its root arena.
fn escaped() -> u8[:] {
    var arena = goosemem::ByteArena { .. };
    guard goosemem::init_arena(arena, 16, 1) else { abort("arena init"); }
    let budget = goosemem::root_budget(arena);
    let span, error = goosemem::try_append(arena, budget, "escape");
    guard error == goosemem::ARENA_OK else { abort("append"); }
    let bytes, found = goosemem::view(arena, span);
    guard found else { abort("view"); }
    return bytes;
}

fn main() { print(escaped()); }
