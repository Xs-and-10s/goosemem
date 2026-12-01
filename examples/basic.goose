import std;
import goosemem from "..";

struct Entity { x: f32, y: f32 }

fn main() {
    var entities = goosemem::Pool<Entity> { .. };
    assert(goosemem::init(entities, 1024));

    let player, error = goosemem::try_insert(entities, Entity { x: 10.0, y: 20.0 });
    assert(error == goosemem::POOL_OK);

    let entity = goosemem::get(entities, player);
    if entity { print("player at ", entity.x, ", ", entity.y); }

    assert(goosemem::try_remove(entities, player));
    assert(!goosemem::resolves(entities, player));

    var bytes = goosemem::ByteArena { .. };
    assert(goosemem::init_arena(bytes, 64, 1));
    let budget = goosemem::root_budget(bytes);
    let greeting, arena_error = goosemem::try_append(bytes, budget, "hello arena");
    assert(arena_error == goosemem::ARENA_OK);
    let greeting_bytes, found = goosemem::view(bytes, greeting);
    assert(found);
    print(greeting_bytes);

    var scratch = goosemem::ScratchRuntime { .. };
    assert(goosemem::init_scratch(scratch, bytes, 4, 1));
    let mark, scratch_error = goosemem::begin_scratch(scratch, bytes);
    assert(scratch_error == goosemem::SCRATCH_OK);
    let _, temporary_error = goosemem::try_append(bytes, budget, " temporary");
    assert(temporary_error == goosemem::ARENA_OK);
    assert(goosemem::reset_scratch(scratch, bytes, mark));
    assert(goosemem::used(bytes) == greeting.len);

    var fixed_backing: u8[64] = [0; 64];
    var fixed_state = goosemem::FixedArenaState { .. };
    let fixed = goosemem::fixed_arena(fixed_state, fixed_backing[..], 2);
    let fixed_budget = goosemem::fixed_root_budget(fixed);
    let fixed_greeting, fixed_error =
        goosemem::try_fixed_append(fixed, fixed_budget, "hello fixed arena");
    assert(fixed_error == goosemem::ARENA_OK);
    let fixed_bytes, fixed_found = goosemem::fixed_view(fixed, fixed_greeting);
    assert(fixed_found);
    print(fixed_bytes);

    let aligned, aligned_error = goosemem::try_fixed_reserve_offset_aligned(
        fixed,
        fixed_budget,
        8,
        16,
    );
    assert(aligned_error == goosemem::ARENA_OK);
    assert(aligned.span.start % 16 == 0);
}
