import std;
import goosemem from "../..";

struct Pair { left: i32, right: i32 }

fn placed(bytes: u8[:]) -> Pair& {
    // Goose intentionally has no safe zero-copy u8-to-Pair reinterpretation.
    // An offset-aligned byte reservation cannot manufacture typed storage.
    return bytes[0];
}

fn main() {
    var backing: u8[8] = [0; 8];
    let _ = placed(backing[..]);
}
