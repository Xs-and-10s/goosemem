import std;
import goosemem from "..";

var BACKING: u8[4096] = [165; 4096];

fn main() {
    var state = goosemem::FixedArenaState { .. };
    let arena = goosemem::fixed_arena(state, BACKING[..], 1);
    let budget = goosemem::fixed_root_budget(arena);
    let reservation, error =
        goosemem::try_fixed_reserve_offset_aligned(arena, budget, 8, 64);
    assert(error == goosemem::ARENA_OK);
    assert(reservation.span.start == 0);
    assert(reservation.padding == 0);
    assert(goosemem::fixed_used(arena) == 8);
}
