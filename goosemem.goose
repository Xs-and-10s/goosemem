namespace goosemem;

let MAX_SERIAL:            i64 = 9223372036854775807;
let POOL_OK:               i64 = 0;
let POOL_AT_CAPACITY:      i64 = 1;
let POOL_SERIAL_EXHAUSTED: i64 = 2;

let ARENA_OK:                i64 = 0;
let ARENA_AT_CAPACITY:       i64 = 1;
let ARENA_BUDGET_MISMATCH:   i64 = 2;
let ARENA_INVALID_COUNT:     i64 = 3;
let ARENA_INVALID_ALIGNMENT: i64 = 4;

let SCRATCH_OK:               i64 = 0;
let SCRATCH_AT_DEPTH:         i64 = 1;
let SCRATCH_SERIAL_EXHAUSTED: i64 = 2;
let SCRATCH_RUNTIME_MISMATCH: i64 = 3;

struct Handle {
    slot:   i64,
    serial: i64,
}

fn invalid_handle() -> Handle {
    return Handle { slot: -1, serial: 0 };
}

fn same_handle(a: Handle, b: Handle) -> bool {
    return a.slot == b.slot && a.serial == b.serial;
}

fn is_valid(handle: Handle) -> bool {
    return handle.slot >= 0 && handle.serial > 0;
}

// A bounded, occupancy-aware, generation-safe pool. This repeats the small
// slot/free-list mechanism from stdlib slot_pool because Goose root owners
// cannot be nested by value. The additional arrays are the policy that
// slot_pool intentionally does not provide.
root struct Pool<T> {
    items:      T[>..]    = [],
    free_slots: i64[>..<] = [],
    // Positive means live; the corresponding negative value means vacant.
    // Zero is never published. This folds occupancy into the serial without
    // weakening stale-handle checks.
    serials:     i64[>..<] = [],
    max_items:   i64       = 0,
    configured:  bool      = false,
    live_count:  i64       = 0,
    high_water:  i64       = 0,
    blocked:     i64       = 0,
    allocations: i64       = 0,
    releases:    i64       = 0,
    stale_ops:   i64       = 0,
}

struct PoolStats {
    capacity:        i64,
    slots:           i64,
    live:            i64,
    live_high_water: i64,
    blocked:         i64,
    allocations:     i64,
    releases:        i64,
    stale_ops:       i64,
}

fn init<T>(pool: Pool<T>&, max_items: i64) -> bool {
    if pool.configured || max_items < 0 || pool.items.len != 0 ||
        pool.free_slots.len != 0 || pool.serials.len != 0 || pool.live_count != 0 ||
        pool.high_water != 0 || pool.blocked != 0 ||
        pool.allocations != 0 || pool.releases != 0 || pool.stale_ops != 0 {
        return false;
    }
    pool.max_items = max_items;
    pool.configured = true;
    return true;
}

fn shape_valid<T>(pool: Pool<T>&) -> bool {
    return pool.configured && pool.max_items >= 0 &&
        pool.items.len == pool.serials.len && pool.items.len <= pool.max_items &&
        pool.live_count >= 0 && pool.live_count <= pool.items.len &&
        pool.high_water >= pool.live_count && pool.high_water <= pool.max_items;
}

fn stats<T>(pool: Pool<T>&) -> PoolStats {
    return PoolStats {
        capacity:        pool.max_items,
        slots:           pool.items.len,
        live:            pool.live_count,
        live_high_water: pool.high_water,
        blocked:         pool.blocked,
        allocations:     pool.allocations,
        releases:        pool.releases,
        stale_ops:       pool.stale_ops,
    };
}

fn resolves<T>(pool: Pool<T>&, handle: Handle) -> bool {
    if handle.slot < 0 || handle.slot >= pool.items.len { return false; }
    return handle.serial > 0 && pool.serials[handle.slot] == handle.serial;
}

fn get<T>(pool: Pool<T>&, handle: Handle) -> T? {
    if !resolves(pool, handle) { return null; }
    return pool.items[handle.slot];
}

fn try_insert<T>(pool: Pool<T>&, value: T) -> Handle, i64 {
    guard pool.configured else { abort("goosemem.Pool: uninitialized pool"); }

    if pool.free_slots.len > 0 {
        let slot = pool.free_slots[pool.free_slots.len - 1];
        guard slot >= 0 && slot < pool.items.len && pool.serials[slot] < 0 else {
            abort("goosemem.Pool: corrupt free list");
        }
        if pool.serials[slot] == -MAX_SERIAL {
            pool.blocked += 1;
            return invalid_handle(), POOL_SERIAL_EXHAUSTED;
        }

        pool.free_slots.pop();
        pool.serials[slot] = 1 - pool.serials[slot];
        pool.items[slot] .= value;
        pool.live_count += 1;
        pool.allocations += 1;
        if pool.live_count > pool.high_water { pool.high_water = pool.live_count; }
        return Handle { slot: slot, serial: pool.serials[slot] }, POOL_OK;
    }

    if pool.items.len >= pool.max_items {
        pool.blocked += 1;
        return invalid_handle(), POOL_AT_CAPACITY;
    }

    let slot = pool.items.len;
    pool.items.push(value);
    pool.serials.push(1);
    pool.live_count += 1;
    pool.allocations += 1;
    if pool.live_count > pool.high_water { pool.high_water = pool.live_count; }
    return Handle { slot: slot, serial: 1 }, POOL_OK;
}

fn try_remove<T>(pool: Pool<T>&, handle: Handle) -> bool {
    guard pool.configured else { abort("goosemem.Pool: uninitialized pool"); }
    if !resolves(pool, handle) { pool.stale_ops += 1; return false; }

    pool.serials[handle.slot] = -handle.serial;
    pool.free_slots.push(handle.slot);
    pool.live_count -= 1;
    pool.releases += 1;
    return true;
}

// A numeric locator is stable while the arena grows. A slice is deliberately
// resolved only for the phase that consumes it.
struct Span {
    start: i64,
    len:   i64,
}

// An offset-aligned reservation is aligned relative to byte zero of its arena.
// It makes no claim about the arena's absolute address, which Goose does not
// expose and whose u8 backing has language alignment one.
struct OffsetReservation {
    span:      Span,
    padding:   i64,
    consumed:  i64,
    alignment: i64,
}

fn invalid_offset_reservation() -> OffsetReservation {
    return OffsetReservation {
        span:      invalid_span(),
        padding:   0,
        consumed:  0,
        alignment: 0,
    };
}

fn valid_offset_alignment(alignment: i64) -> bool {
    return alignment > 0 && (alignment & (alignment - 1)) == 0;
}

// Computes without `position + alignment - 1`, so even extreme i64 inputs
// cannot overflow. The caller must separately validate authority identity.
fn offset_reservation_plan(
    position:  i64,
    ceiling:   i64,
    size:      i64,
    alignment: i64,
) -> i64, i64, i64 {
    if size < 0 { return 0, 0, ARENA_INVALID_COUNT; }
    if !valid_offset_alignment(alignment) {
        return 0, 0, ARENA_INVALID_ALIGNMENT;
    }
    if position < 0 || ceiling < position {
        return 0, 0, ARENA_BUDGET_MISMATCH;
    }
    let remainder = position % alignment;
    let padding = if remainder == 0 { 0 } else { alignment - remainder };
    let available = ceiling - position;
    if padding > available { return padding, 0, ARENA_AT_CAPACITY; }
    if size > available - padding { return padding, 0, ARENA_AT_CAPACITY; }
    return padding, padding + size, ARENA_OK;
}

struct Budget {
    identity: i64,
    ceiling:  i64,
}

root struct ByteArena {
    bytes:         u8[>..<] = [],
    max_bytes:     i64      = 0,
    identity:      i64      = 0,
    configured:    bool     = false,
    high_water:    i64      = 0,
    blocked:       i64      = 0,
    allocations:   i64      = 0,
    bytes_added:   i64      = 0,
    invalid_ops:   i64      = 0,
    rewinds:       i64      = 0,
    bytes_rewound: i64      = 0,
    // Fixed metadata only: the optional checked mark tape lives in its own
    // root owner, so an ordinary arena still owns exactly one data stack.
    active_scratch_depth:   i64 = 0,
    active_scratch_runtime: i64 = 0,
}

struct ArenaStats {
    capacity:      i64,
    current:       i64,
    high_water:    i64,
    blocked:       i64,
    allocations:   i64,
    bytes_added:   i64,
    invalid_ops:   i64,
    rewinds:       i64,
    bytes_rewound: i64,
}

fn invalid_span() -> Span {
    return Span { start: -1, len: 0 };
}

// Identity is caller-assigned and must be unique among arenas whose budgets
// may meet. Goose has no package-private fields, so this is an API contract.
fn init_arena(arena: ByteArena&, max_bytes: i64, identity: i64) -> bool {
    if arena.configured || max_bytes < 0 || identity <= 0 ||
        arena.bytes.len != 0 || arena.max_bytes != 0 || arena.identity != 0 ||
        arena.high_water != 0 || arena.blocked != 0 ||
        arena.allocations != 0 || arena.bytes_added != 0 ||
        arena.invalid_ops != 0 || arena.rewinds != 0 || arena.bytes_rewound != 0 ||
        arena.active_scratch_depth != 0 || arena.active_scratch_runtime != 0 {
        return false;
    }
    arena.max_bytes = max_bytes;
    arena.identity = identity;
    arena.configured = true;
    return true;
}

fn arena_shape_valid(arena: ByteArena&) -> bool {
    return arena.configured && arena.max_bytes >= 0 && arena.identity > 0 &&
        arena.bytes.len <= arena.max_bytes && arena.high_water >= arena.bytes.len &&
        arena.high_water <= arena.max_bytes && arena.rewinds >= 0 &&
        arena.bytes_rewound >= 0 && arena.active_scratch_depth >= 0 &&
        ((arena.active_scratch_depth == 0 && arena.active_scratch_runtime == 0) ||
         (arena.active_scratch_depth > 0 && arena.active_scratch_runtime > 0));
}

fn arena_stats(arena: ByteArena&) -> ArenaStats {
    return ArenaStats {
        capacity:      arena.max_bytes,
        current:       arena.bytes.len,
        high_water:    arena.high_water,
        blocked:       arena.blocked,
        allocations:   arena.allocations,
        bytes_added:   arena.bytes_added,
        invalid_ops:   arena.invalid_ops,
        rewinds:       arena.rewinds,
        bytes_rewound: arena.bytes_rewound,
    };
}

fn used(arena: ByteArena&) -> i64 { return arena.bytes.len; }

fn remaining(arena: ByteArena&) -> i64 {
    guard arena.configured else { return 0; }
    return arena.max_bytes - arena.bytes.len;
}

fn root_budget(arena: ByteArena&) -> Budget {
    guard arena.configured else { abort("goosemem.ByteArena: uninitialized arena"); }
    return Budget { identity: arena.identity, ceiling: arena.max_bytes };
}

// A child receives authority over at most `additional` bytes beyond current
// use, further restricted by the parent ceiling.
fn sub_budget(arena: ByteArena&, parent: Budget, additional: i64) -> Budget, i64 {
    guard arena.configured else { abort("goosemem.ByteArena: uninitialized arena"); }
    if additional < 0 {
        arena.invalid_ops += 1;
        return Budget { identity: 0, ceiling: -1 }, ARENA_INVALID_COUNT;
    }
    if parent.identity != arena.identity || parent.ceiling < arena.bytes.len ||
        parent.ceiling > arena.max_bytes {
        arena.invalid_ops += 1;
        return Budget { identity: 0, ceiling: -1 }, ARENA_BUDGET_MISMATCH;
    }
    var ceiling = parent.ceiling;
    if additional <= parent.ceiling - arena.bytes.len {
        ceiling = arena.bytes.len + additional;
    }
    return Budget { identity: arena.identity, ceiling: ceiling }, ARENA_OK;
}

fn growth_error(arena: ByteArena&, budget: Budget, count: i64) -> i64 {
    if count < 0 { return ARENA_INVALID_COUNT; }
    if budget.identity != arena.identity || budget.ceiling < arena.bytes.len ||
        budget.ceiling > arena.max_bytes {
        return ARENA_BUDGET_MISMATCH;
    }
    if count > budget.ceiling - arena.bytes.len { return ARENA_AT_CAPACITY; }
    return ARENA_OK;
}

fn note_arena_failure(arena: ByteArena&, error: i64) {
    if error == ARENA_AT_CAPACITY { arena.blocked += 1; }
    else { arena.invalid_ops += 1; }
}

fn note_arena_growth(arena: ByteArena&, count: i64) {
    // Zero-byte operations are successful no-ops, not allocations.
    if count == 0 { return; }
    arena.allocations += 1;
    arena.bytes_added += count;
    if arena.bytes.len > arena.high_water { arena.high_water = arena.bytes.len; }
}

fn try_push(arena: ByteArena&, budget: Budget, byte: u8) -> Span, i64 {
    guard arena.configured else { abort("goosemem.ByteArena: uninitialized arena"); }
    let error = growth_error(arena, budget, 1);
    if error != ARENA_OK {
        note_arena_failure(arena, error);
        return invalid_span(), error;
    }
    let start = arena.bytes.len;
    arena.bytes.push(byte);
    note_arena_growth(arena, 1);
    return Span { start: start, len: 1 }, ARENA_OK;
}

fn try_append(arena: ByteArena&, budget: Budget, source: const u8[:]) -> Span, i64 {
    guard arena.configured else { abort("goosemem.ByteArena: uninitialized arena"); }
    let error = growth_error(arena, budget, source.len);
    if error != ARENA_OK {
        note_arena_failure(arena, error);
        return invalid_span(), error;
    }
    let start = arena.bytes.len;
    arena.bytes.append(source);
    note_arena_growth(arena, source.len);
    return Span { start: start, len: source.len }, ARENA_OK;
}

// The whole count is authorized before the first byte is written, so every
// recoverable failure is atomic.
fn try_fill(arena: ByteArena&, budget: Budget, count: i64, byte: u8) -> Span, i64 {
    guard arena.configured else { abort("goosemem.ByteArena: uninitialized arena"); }
    let error = growth_error(arena, budget, count);
    if error != ARENA_OK {
        note_arena_failure(arena, error);
        return invalid_span(), error;
    }
    let start = arena.bytes.len;
    for _ in count { arena.bytes.push(byte); }
    note_arena_growth(arena, count);
    return Span { start: start, len: count }, ARENA_OK;
}

// Reserves a zeroed payload whose start is a multiple of `alignment` relative
// to the arena's byte zero. Padding is charged to the budget and zeroed too.
// A zero-sized request still consumes padding when needed to establish the
// requested offset; at an already aligned cursor it is a successful no-op.
fn try_reserve_offset_aligned(
    arena:     ByteArena&,
    budget:    Budget,
    size:      i64,
    alignment: i64,
) -> OffsetReservation, i64 {
    guard arena.configured else { abort("goosemem.ByteArena: uninitialized arena"); }
    if budget.identity != arena.identity || budget.ceiling < arena.bytes.len ||
        budget.ceiling > arena.max_bytes {
        note_arena_failure(arena, ARENA_BUDGET_MISMATCH);
        return invalid_offset_reservation(), ARENA_BUDGET_MISMATCH;
    }
    let padding, consumed, error = offset_reservation_plan(
        arena.bytes.len,
        budget.ceiling,
        size,
        alignment,
    );
    if error != ARENA_OK {
        note_arena_failure(arena, error);
        return invalid_offset_reservation(), error;
    }
    let start = arena.bytes.len + padding;
    for _ in consumed { arena.bytes.push(0); }
    note_arena_growth(arena, consumed);
    return OffsetReservation {
        span:      Span { start: start, len: size },
        padding:   padding,
        consumed:  consumed,
        alignment: alignment,
    }, ARENA_OK;
}

fn offset_reservation_valid(arena: ByteArena&, reservation: OffsetReservation) -> bool {
    return reservation.padding >= 0 && reservation.consumed >= reservation.padding &&
        valid_offset_alignment(reservation.alignment) &&
        reservation.span.len == reservation.consumed - reservation.padding &&
        reservation.span.start % reservation.alignment == 0 &&
        span_valid(arena, reservation.span);
}

fn span_valid(arena: ByteArena&, span: Span) -> bool {
    return span.start >= 0 && span.len >= 0 && span.start <= arena.bytes.len &&
        span.len <= arena.bytes.len - span.start;
}

// Invalid spans return an empty view plus false; callers never need to index
// before validation.
fn view(arena: ByteArena&, span: Span) -> u8[:], bool {
    if !span_valid(arena, span) { return arena.bytes[..0], false; }
    return arena.bytes[span.start..span.start + span.len], true;
}

// Direct marks carry no runtime stack. They are intentionally linear by
// convention and are for lexically balanced AOT code. Reusing an old direct
// mark is not detected; runtime-shaped code must use ScratchRuntime instead.
struct DirectMark {
    identity: i64,
    length:   i64,
}

fn direct_mark(arena: ByteArena&) -> DirectMark {
    guard arena.configured else { abort("goosemem.ByteArena: uninitialized arena"); }
    return DirectMark { identity: arena.identity, length: arena.bytes.len };
}

fn direct_rewind(arena: ByteArena&, mark: DirectMark) -> bool {
    guard arena.configured else { abort("goosemem.ByteArena: uninitialized arena"); }
    if mark.identity != arena.identity || mark.length < 0 ||
        mark.length > arena.bytes.len || arena.active_scratch_depth != 0 {
        arena.invalid_ops += 1;
        return false;
    }
    let released = arena.bytes.len - mark.length;
    arena.bytes.resize(mark.length);
    arena.rewinds += 1;
    arena.bytes_rewound += released;
    return true;
}

struct ScratchMark {
    arena_identity:   i64,
    runtime_identity: i64,
    length:           i64,
    depth:            i64,
    serial:           i64,
    valid:            bool,
}

fn invalid_scratch_mark() -> ScratchMark {
    return ScratchMark {
        arena_identity:   0,
        runtime_identity: 0,
        length:           -1,
        depth:            -1,
        serial:           0,
        valid:            false,
    };
}

// Checked scratch is optional and separately owned. This avoids adding a
// second data stack to every ByteArena merely to support runtime nesting.
root struct ScratchRuntime {
    serials:          i64[>..<] = [],
    max_depth:        i64       = 0,
    arena_identity:   i64       = 0,
    runtime_identity: i64       = 0,
    configured:       bool      = false,
    next_serial:      i64       = 0,
    peak_depth:       i64       = 0,
    blocked:          i64       = 0,
    scopes:           i64       = 0,
    rollbacks:        i64       = 0,
    commits:          i64       = 0,
    invalid_ops:      i64       = 0,
    bytes_rewound:    i64       = 0,
}

struct ScratchStats {
    depth_capacity: i64,
    current_depth:  i64,
    peak_depth:     i64,
    blocked:        i64,
    scopes:         i64,
    rollbacks:      i64,
    commits:        i64,
    invalid_ops:    i64,
    bytes_rewound:  i64,
}

// Runtime identity is caller-assigned and must be unique among scratch
// runtimes whose marks may meet.
fn init_scratch(
    runtime:          ScratchRuntime&,
    arena:            ByteArena&,
    max_depth:        i64,
    runtime_identity: i64,
) -> bool {
    guard arena.configured else { return false; }
    if runtime.configured || max_depth < 0 || runtime_identity <= 0 ||
        runtime.serials.len != 0 || runtime.max_depth != 0 ||
        runtime.arena_identity != 0 || runtime.runtime_identity != 0 ||
        runtime.next_serial != 0 || runtime.peak_depth != 0 ||
        runtime.blocked != 0 || runtime.scopes != 0 ||
        runtime.rollbacks != 0 || runtime.commits != 0 ||
        runtime.invalid_ops != 0 || runtime.bytes_rewound != 0 {
        return false;
    }
    runtime.max_depth = max_depth;
    runtime.arena_identity = arena.identity;
    runtime.runtime_identity = runtime_identity;
    runtime.configured = true;
    return true;
}

fn scratch_shape_valid(runtime: ScratchRuntime&, arena: ByteArena&) -> bool {
    if !runtime.configured || !arena.configured || runtime.max_depth < 0 ||
        runtime.arena_identity != arena.identity || runtime.runtime_identity <= 0 ||
        runtime.serials.len > runtime.max_depth || runtime.next_serial < 0 ||
        runtime.next_serial > MAX_SERIAL ||
        runtime.peak_depth < runtime.serials.len ||
        runtime.peak_depth > runtime.max_depth {
        return false;
    }
    if runtime.serials.len == 0 { return true; }
    return arena.active_scratch_runtime == runtime.runtime_identity &&
        arena.active_scratch_depth == runtime.serials.len;
}

fn scratch_stats(runtime: ScratchRuntime&) -> ScratchStats {
    return ScratchStats {
        depth_capacity: runtime.max_depth,
        current_depth:  runtime.serials.len,
        peak_depth:     runtime.peak_depth,
        blocked:        runtime.blocked,
        scopes:         runtime.scopes,
        rollbacks:      runtime.rollbacks,
        commits:        runtime.commits,
        invalid_ops:    runtime.invalid_ops,
        bytes_rewound:  runtime.bytes_rewound,
    };
}

fn scratch_pair_matches(runtime: ScratchRuntime&, arena: ByteArena&) -> bool {
    return runtime.configured && arena.configured &&
        runtime.arena_identity == arena.identity &&
        ((arena.active_scratch_depth == 0 && runtime.serials.len == 0) ||
            (arena.active_scratch_runtime == runtime.runtime_identity &&
             arena.active_scratch_depth == runtime.serials.len));
}

fn begin_scratch(runtime: ScratchRuntime&, arena: ByteArena&) -> ScratchMark, i64 {
    if !scratch_pair_matches(runtime, arena) {
        runtime.invalid_ops += 1;
        return invalid_scratch_mark(), SCRATCH_RUNTIME_MISMATCH;
    }
    if runtime.serials.len >= runtime.max_depth {
        runtime.blocked += 1;
        return invalid_scratch_mark(), SCRATCH_AT_DEPTH;
    }
    if runtime.next_serial >= MAX_SERIAL {
        runtime.blocked += 1;
        return invalid_scratch_mark(), SCRATCH_SERIAL_EXHAUSTED;
    }
    runtime.next_serial += 1;
    runtime.serials.push(runtime.next_serial);
    arena.active_scratch_depth += 1;
    arena.active_scratch_runtime = runtime.runtime_identity;
    runtime.scopes += 1;
    if runtime.serials.len > runtime.peak_depth {
        runtime.peak_depth = runtime.serials.len;
    }
    return ScratchMark {
        arena_identity:   arena.identity,
        runtime_identity: runtime.runtime_identity,
        length:           arena.bytes.len,
        depth:            runtime.serials.len,
        serial:           runtime.next_serial,
        valid:            true,
    }, SCRATCH_OK;
}

fn scratch_mark_is_top(
    runtime: ScratchRuntime&,
    arena:   ByteArena&,
    mark:    ScratchMark,
) -> bool {
    return scratch_pair_matches(runtime, arena) && mark.valid &&
        mark.arena_identity == arena.identity &&
        mark.runtime_identity == runtime.runtime_identity &&
        mark.length >= 0 && mark.length <= arena.bytes.len &&
        mark.depth > 0 && mark.depth == runtime.serials.len &&
        mark.depth == arena.active_scratch_depth &&
        runtime.serials[runtime.serials.len - 1] == mark.serial;
}

fn close_scratch_top(runtime: ScratchRuntime&, arena: ByteArena&) {
    runtime.serials.pop();
    arena.active_scratch_depth -= 1;
    if arena.active_scratch_depth == 0 { arena.active_scratch_runtime = 0; }
}

fn reset_scratch(
    runtime: ScratchRuntime&,
    arena:   ByteArena&,
    mark:    ScratchMark,
) -> bool {
    if !scratch_mark_is_top(runtime, arena, mark) {
        runtime.invalid_ops += 1;
        return false;
    }
    let released = arena.bytes.len - mark.length;
    arena.bytes.resize(mark.length);
    close_scratch_top(runtime, arena);
    runtime.rollbacks += 1;
    runtime.bytes_rewound += released;
    arena.rewinds += 1;
    arena.bytes_rewound += released;
    return true;
}

fn commit_scratch(
    runtime: ScratchRuntime&,
    arena:   ByteArena&,
    mark:    ScratchMark,
) -> bool {
    if !scratch_mark_is_top(runtime, arena, mark) {
        runtime.invalid_ops += 1;
        return false;
    }
    close_scratch_top(runtime, arena);
    runtime.commits += 1;
    return true;
}

// Caller-backed fixed storage has two parts. The root state is the unique
// cursor/metrics owner; FixedArena is a cheap borrowed capability over that
// state and the caller's exact mutable byte slice. Copies of FixedArena share
// one cursor rather than creating divergent allocation state.
root struct FixedArenaState {
    capacity:      i64  = 0,
    used_bytes:    i64  = 0,
    identity:      i64  = 0,
    configured:    bool = false,
    high_water:    i64  = 0,
    blocked:       i64  = 0,
    allocations:   i64  = 0,
    bytes_added:   i64  = 0,
    invalid_ops:   i64  = 0,
    rewinds:       i64  = 0,
    bytes_rewound: i64  = 0,
}

struct FixedArena {
    bytes: u8[:],
    state: FixedArenaState&,
}

// Configuration errors are programmer errors here: unlike ByteArena, this
// factory must return a capability borrowing both inputs. Passing a shorter
// slice is how a caller intentionally exposes less than the physical array.
fn fixed_arena(
    state:    FixedArenaState&,
    backing:  u8[:],
    identity: i64,
) -> FixedArena {
    guard !state.configured && identity > 0 && state.capacity == 0 &&
        state.used_bytes == 0 && state.identity == 0 && state.high_water == 0 &&
        state.blocked == 0 && state.allocations == 0 && state.bytes_added == 0 &&
        state.invalid_ops == 0 && state.rewinds == 0 && state.bytes_rewound == 0
    else { abort("goosemem.FixedArena: invalid initial state or identity"); }
    state.capacity = backing.len;
    state.identity = identity;
    state.configured = true;
    return FixedArena { bytes: backing, state: state };
}

fn fixed_shape_valid(arena: FixedArena) -> bool {
    return arena.state.configured && arena.state.identity > 0 &&
        arena.state.capacity == arena.bytes.len && arena.state.used_bytes >= 0 &&
        arena.state.used_bytes <= arena.state.capacity &&
        arena.state.high_water >= arena.state.used_bytes &&
        arena.state.high_water <= arena.state.capacity &&
        arena.state.rewinds >= 0 && arena.state.bytes_rewound >= 0;
}

fn fixed_stats(arena: FixedArena) -> ArenaStats {
    return ArenaStats {
        capacity:      arena.state.capacity,
        current:       arena.state.used_bytes,
        high_water:    arena.state.high_water,
        blocked:       arena.state.blocked,
        allocations:   arena.state.allocations,
        bytes_added:   arena.state.bytes_added,
        invalid_ops:   arena.state.invalid_ops,
        rewinds:       arena.state.rewinds,
        bytes_rewound: arena.state.bytes_rewound,
    };
}

fn fixed_used(arena: FixedArena) -> i64 { return arena.state.used_bytes; }

fn fixed_remaining(arena: FixedArena) -> i64 {
    guard arena.state.configured else { return 0; }
    return arena.state.capacity - arena.state.used_bytes;
}

fn fixed_root_budget(arena: FixedArena) -> Budget {
    guard arena.state.configured else {
        abort("goosemem.FixedArena: uninitialized arena");
    }
    return Budget { identity: arena.state.identity, ceiling: arena.state.capacity };
}

fn fixed_sub_budget(
    arena:      FixedArena,
    parent:     Budget,
    additional: i64,
) -> Budget, i64 {
    guard arena.state.configured else {
        abort("goosemem.FixedArena: uninitialized arena");
    }
    if additional < 0 {
        arena.state.invalid_ops += 1;
        return Budget { identity: 0, ceiling: -1 }, ARENA_INVALID_COUNT;
    }
    if parent.identity != arena.state.identity ||
        parent.ceiling < arena.state.used_bytes ||
        parent.ceiling > arena.state.capacity {
        arena.state.invalid_ops += 1;
        return Budget { identity: 0, ceiling: -1 }, ARENA_BUDGET_MISMATCH;
    }
    var ceiling = parent.ceiling;
    if additional <= parent.ceiling - arena.state.used_bytes {
        ceiling = arena.state.used_bytes + additional;
    }
    return Budget { identity: arena.state.identity, ceiling: ceiling }, ARENA_OK;
}

fn fixed_growth_error(arena: FixedArena, budget: Budget, count: i64) -> i64 {
    if count < 0 { return ARENA_INVALID_COUNT; }
    if budget.identity != arena.state.identity ||
        budget.ceiling < arena.state.used_bytes ||
        budget.ceiling > arena.state.capacity {
        return ARENA_BUDGET_MISMATCH;
    }
    if count > budget.ceiling - arena.state.used_bytes { return ARENA_AT_CAPACITY; }
    return ARENA_OK;
}

fn note_fixed_failure(arena: FixedArena, error: i64) {
    if error == ARENA_AT_CAPACITY { arena.state.blocked += 1; }
    else { arena.state.invalid_ops += 1; }
}

fn note_fixed_growth(arena: FixedArena, count: i64) {
    if count == 0 { return; }
    arena.state.used_bytes += count;
    arena.state.allocations += 1;
    arena.state.bytes_added += count;
    if arena.state.used_bytes > arena.state.high_water {
        arena.state.high_water = arena.state.used_bytes;
    }
}

fn try_fixed_push(arena: FixedArena, budget: Budget, byte: u8) -> Span, i64 {
    guard arena.state.configured else {
        abort("goosemem.FixedArena: uninitialized arena");
    }
    let error = fixed_growth_error(arena, budget, 1);
    if error != ARENA_OK {
        note_fixed_failure(arena, error);
        return invalid_span(), error;
    }
    let start = arena.state.used_bytes;
    arena.bytes[start] = byte;
    note_fixed_growth(arena, 1);
    return Span { start: start, len: 1 }, ARENA_OK;
}

// Copy order is first-to-last, matching std.copy_into. Source and destination
// may alias safely, but overlapping forward copies intentionally have that
// deterministic order rather than memmove semantics.
fn try_fixed_append(
    arena:  FixedArena,
    budget: Budget,
    source: const u8[:],
) -> Span, i64 {
    guard arena.state.configured else {
        abort("goosemem.FixedArena: uninitialized arena");
    }
    let error = fixed_growth_error(arena, budget, source.len);
    if error != ARENA_OK {
        note_fixed_failure(arena, error);
        return invalid_span(), error;
    }
    let start = arena.state.used_bytes;
    for index in source.len { arena.bytes[start + index] = source[index]; }
    note_fixed_growth(arena, source.len);
    return Span { start: start, len: source.len }, ARENA_OK;
}

fn try_fixed_fill(
    arena:  FixedArena,
    budget: Budget,
    count:  i64,
    byte:   u8,
) -> Span, i64 {
    guard arena.state.configured else {
        abort("goosemem.FixedArena: uninitialized arena");
    }
    let error = fixed_growth_error(arena, budget, count);
    if error != ARENA_OK {
        note_fixed_failure(arena, error);
        return invalid_span(), error;
    }
    let start = arena.state.used_bytes;
    for index in count { arena.bytes[start + index] = byte; }
    note_fixed_growth(arena, count);
    return Span { start: start, len: count }, ARENA_OK;
}

fn try_fixed_reserve_offset_aligned(
    arena:     FixedArena,
    budget:    Budget,
    size:      i64,
    alignment: i64,
) -> OffsetReservation, i64 {
    guard arena.state.configured else {
        abort("goosemem.FixedArena: uninitialized arena");
    }
    if budget.identity != arena.state.identity ||
        budget.ceiling < arena.state.used_bytes ||
        budget.ceiling > arena.state.capacity {
        note_fixed_failure(arena, ARENA_BUDGET_MISMATCH);
        return invalid_offset_reservation(), ARENA_BUDGET_MISMATCH;
    }
    let padding, consumed, error = offset_reservation_plan(
        arena.state.used_bytes,
        budget.ceiling,
        size,
        alignment,
    );
    if error != ARENA_OK {
        note_fixed_failure(arena, error);
        return invalid_offset_reservation(), error;
    }
    let old_used = arena.state.used_bytes;
    let start = old_used + padding;
    for index in consumed { arena.bytes[old_used + index] = 0; }
    note_fixed_growth(arena, consumed);
    return OffsetReservation {
        span:      Span { start: start, len: size },
        padding:   padding,
        consumed:  consumed,
        alignment: alignment,
    }, ARENA_OK;
}

fn fixed_offset_reservation_valid(
    arena:       FixedArena,
    reservation: OffsetReservation,
) -> bool {
    return reservation.padding >= 0 && reservation.consumed >= reservation.padding &&
        valid_offset_alignment(reservation.alignment) &&
        reservation.span.len == reservation.consumed - reservation.padding &&
        reservation.span.start % reservation.alignment == 0 &&
        fixed_span_valid(arena, reservation.span);
}

fn fixed_span_valid(arena: FixedArena, span: Span) -> bool {
    return span.start >= 0 && span.len >= 0 &&
        span.start <= arena.state.used_bytes &&
        span.len <= arena.state.used_bytes - span.start;
}

fn fixed_view(arena: FixedArena, span: Span) -> u8[:], bool {
    if !fixed_span_valid(arena, span) { return arena.bytes[..0], false; }
    return arena.bytes[span.start..span.start + span.len], true;
}

fn fixed_mark(arena: FixedArena) -> DirectMark {
    guard arena.state.configured else {
        abort("goosemem.FixedArena: uninitialized arena");
    }
    return DirectMark {
        identity: arena.state.identity,
        length:   arena.state.used_bytes,
    };
}

// Only the logical cursor moves. The physical slice never resizes, so a view
// can safely cross this helper; the view's *logical* validity still ends if it
// lies in the rewound suffix.
fn fixed_rewind(arena: FixedArena, mark: DirectMark) -> bool {
    guard arena.state.configured else {
        abort("goosemem.FixedArena: uninitialized arena");
    }
    if mark.identity != arena.state.identity || mark.length < 0 ||
        mark.length > arena.state.used_bytes {
        arena.state.invalid_ops += 1;
        return false;
    }
    let released = arena.state.used_bytes - mark.length;
    arena.state.used_bytes = mark.length;
    arena.state.rewinds += 1;
    arena.state.bytes_rewound += released;
    return true;
}
