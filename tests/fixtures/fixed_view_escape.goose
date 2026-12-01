import std;
import goosemem from "../..";

fn escaped() -> u8[:] {
    var backing: u8[64] = [0; 64];
    var state = goosemem::FixedArenaState { .. };
    let arena = goosemem::fixed_arena(state, backing[..], 1);
    let budget = goosemem::fixed_root_budget(arena);
    let span, error = goosemem::try_fixed_fill(arena, budget, 8, 7);
    assert(error == goosemem::ARENA_OK);
    let view, found = goosemem::fixed_view(arena, span);
    assert(found);
    return view;
}

fn main() { let _ = escaped(); }
