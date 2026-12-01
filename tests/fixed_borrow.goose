import std;
import goosemem from "..";

fn checksum(bytes: const u8[:]) -> i64 {
    var sum: i64 = 0;
    for byte in bytes { sum += byte; }
    return sum;
}

fn main() {
    var backing: u8[64] = [0; 64];
    var state = goosemem::FixedArenaState { .. };
    let arena = goosemem::fixed_arena(state, backing[..], 1);
    let budget = goosemem::fixed_root_budget(arena);
    let prefix, error = goosemem::try_fixed_fill(arena, budget, 8, 7);
    assert(error == goosemem::ARENA_OK);
    let view, found = goosemem::fixed_view(arena, prefix);
    assert(found);
    let mark = goosemem::fixed_mark(arena);
    let _, second_error = goosemem::try_fixed_fill(arena, budget, 8, 9);
    assert(second_error == goosemem::ARENA_OK);
    assert(goosemem::fixed_rewind(arena, mark));
    // Compiles because only the logical cursor moved; physical backing did not.
    assert(checksum(view) == 56);
    print("fixed-borrow-ok");
}
