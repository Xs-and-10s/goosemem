import std;
import goosemem from "../..";

fn escaped() -> goosemem::FixedArena {
    var backing: u8[64] = [0; 64];
    var state = goosemem::FixedArenaState { .. };
    return goosemem::fixed_arena(state, backing[..], 1);
}

fn main() { let _ = escaped(); }
