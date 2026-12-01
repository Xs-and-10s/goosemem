# goosemem

[![CI](https://github.com/Xs-and-10s/goosemem/actions/workflows/ci.yml/badge.svg)](https://github.com/Xs-and-10s/goosemem/actions/workflows/ci.yml)

> **Status:** pre-1.0. Pin an exact tag. Minor releases may refine names or
> contracts while downstream feedback is incorporated.

`goosemem` is a deterministic memory-policy package for
[Goose](https://github.com/aardappel/goose). It adds explicit application
bounds, generation-safe identities, checked lifecycle operations, and
observable high-water behavior to Goose-owned storage.

The first five extracted slices are now present: opaque handles with a bounded
typed pool, a root-owned bounded byte arena, explicit direct or checked scratch
scopes, a caller-backed fixed arena that adds no Goose data stack, and
overflow-safe offset-aligned byte reservation.
The extraction source and future modules are recorded in
[`EXTRACTION_INVENTORY.md`](EXTRACTION_INVENTORY.md).
The verified compiler baseline is Goose v2026.4 with Bend 2.0.40; the local
toolchain artifacts are recorded in [`toolchains.lock`](toolchains.lock).

## Bounded typed pool

```goose
import std;
import goosemem from "../goosemem";

struct Entity { x: f32, y: f32 }

fn main() {
    var entities = goosemem::Pool<Entity> { .. };
    assert(goosemem::init(entities, 1024));

    let player, error = goosemem::try_insert(
        entities,
        Entity { x: 10.0, y: 20.0 },
    );
    assert(error == goosemem::POOL_OK);

    let entity = goosemem::get(entities, player);
    if entity { print(entity.x, ", ", entity.y); }

    assert(goosemem::try_remove(entities, player));
    assert(!goosemem::resolves(entities, player));
}
```

The root program declares the package source. Once this repository has a
versioned remote, that can become a pinned git import such as:

```goose
import goosemem from "Xs-and-10s/goosemem@v0.1.0";
```

## Contract

- `init(pool, max_items)` fixes the logical slot bound exactly once.
- `try_insert(pool, value)` returns `(Handle, error)`.
- `get(pool, handle)` returns an optional reference and rechecks identity.
- `resolves(pool, handle)` checks slot bounds and the exact live serial.
- `try_remove(pool, handle)` returns `false` for invalid, stale, or repeated
  removal and cannot affect a replacement in the same slot.
- Freed slots are reused LIFO. Reuse increments the serial before publishing
  the replacement.
- A serial never wraps. Reuse at `MAX_SERIAL` returns
  `POOL_SERIAL_EXHAUSTED` without mutating the slot.
- Capacity failure returns `POOL_AT_CAPACITY` and changes no item, slot,
  identity, live count, or free-list state. It increments only `blocked`.
- `stats(pool)` reports configured capacity, retained slots, current live
  items, peak live items, blocked operations, allocations, releases, and stale
  operations.

`Handle { slot, serial }` is currently representable as two `i64` values, but
consumers should construct invalid values through `invalid_handle` and compare
through `same_handle`. Goose has no field privacy yet, so package invariants are
an API contract rather than an isolation boundary against arbitrary mutation of
public fields.

## Representation

`Pool<T>` is one Goose root owner with three data-stack components:

1. fixed-size typed items;
2. a LIFO free-slot tape; and
3. signed serial state.

A positive serial marks a live slot. Its negative marks the same generation as
vacant. Zero is never published. Folding occupancy into this serial state saves
one parallel array and one Goose data stack while preserving exact stale-handle
rejection.

Goose already supplies `slot_pool<T>`. The first inventory proposed wrapping
it, but Goose root owners cannot be nested by value. A reference wrapper would
force every caller to maintain two separate owners. `Pool<T>` therefore keeps
the same small slot/free-list mechanism and adds the bounded identity policy
directly. It does not replace `slot_pool<T>`: use the standard type when raw
stable slots and caller-enforced lifecycle are sufficient.

The maximum is an application-level logical bound. As with Goose's standard
growable arrays, data stacks reserve virtual address space and commit pages as
used; `goosemem` does not request memory from the OS or claim that `max_items`
is an inline physical buffer.

## Costs and intended use

Generation safety performs more work than a raw slot pool: it reads and writes
serial state, validates every external handle, tracks metrics, and detects
repeated removal.

In an eleven-run local comparison with 500,000 32-byte values and twenty
rounds replacing half the pool, the medians were:

| Pool | Median |
|---|---:|
| `goosemem::Pool` | 0.1278 s |
| stdlib `slot_pool` | 0.0900 s |
| ratio | 1.42× |

This is a deliberately identity-heavy worst-case churn loop and a local
baseline, not a portable promise. Use `slot_pool` for structurally contained
raw slots. Use `goosemem::Pool` when identities cross queues, callbacks, async
suspension, scripts, hot-swap generations, or other reuse boundaries.

The generated contract executable uses eight local data stacks plus globals;
the generic test instantiates two pools. Goose eliminated 18 of 36 index checks
and every slice check. Retained checks are concentrated at external-handle and
free-list indexing, where they protect genuinely dynamic indirection.

## Bounded byte arena

```goose
var bytes = goosemem::ByteArena { .. };
assert(goosemem::init_arena(bytes, 64 * 1024, 1));

let root = goosemem::root_budget(bytes);
let parser, budget_error = goosemem::sub_budget(bytes, root, 4096);
assert(budget_error == goosemem::ARENA_OK);

let token, error = goosemem::try_append(bytes, parser, "bounded input");
assert(error == goosemem::ARENA_OK);
let token_bytes, found = goosemem::view(bytes, token);
assert(found);
```

`ByteArena` is one root-owned growable byte array with an immutable logical
ceiling. It currently has alignment one and does not pretend to be a caller-
supplied physical buffer. Goose reserves virtual data-stack address space and
commits pages as used; `max_bytes` is the program's checked policy bound.

Arena contract:

- `init_arena(arena, max_bytes, identity)` configures an empty arena once.
  The positive identity must be unique among arenas whose budgets may meet.
- `root_budget` authorizes growth through the declared ceiling.
- `sub_budget(arena, parent, additional)` creates an absolute ceiling of
  `min(parent.ceiling, used + additional)`; it can never increase authority.
- `try_push`, `try_append`, and `try_fill` return `(Span, error)`. They preflight
  the complete growth, so recoverable failure writes no prefix.
- `ARENA_AT_CAPACITY` is capacity or delegated-budget backpressure and
  increments `blocked`. Foreign/expired budgets and negative counts increment
  `invalid_ops` instead.
- A zero-byte operation succeeds and returns an empty in-bounds span, but is
  not counted as an allocation.
- `Span { start, len }` is a numeric locator. `view` validates it and creates a
  phase-bounded slice only when needed.
- `arena_stats` reports capacity, current bytes, high water, blocked work,
  successful non-empty allocations, cumulative bytes added, rewinds, bytes
  rewound, and invalid work.

`Budget` is a misuse-resistant program capability, not a cryptographic or
package-sealed authority: Goose currently exposes struct fields, just as it
does for `Handle`. Trusted consumers must not forge budgets or mutate
`ByteArena.bytes` behind the API. The identity check still catches accidental
cross-arena and expired-budget use at runtime.

Without an explicit scratch rewind, successful spans remain range-valid while
the arena lives. Scratch rollback changes that lifetime as described below;
consumers must not treat spans as durable identities.

In an eleven-run local comparison of one million 16-byte fills, the checked
arena median was 0.0306 s versus 0.0294 s for an equivalent direct bounded
growable array, or 1.043x. This is a bulk-write microbenchmark, not a portable
promise. It shows the intended cost shape: checks occur per operation rather
than per byte.

The generated arena contract uses four local data stacks plus one global stack.
Goose eliminated all four index checks and three of four slice checks; the one
retained slice check is at dynamic span-to-view resolution, where validation is
valuable.

## Caller-backed fixed arena

Use `FixedArena` when the application already owns an exact fixed array (local,
global, or a slice of either) and wants a checked logical cursor over it:

```goose
var backing: u8[65536] = [0; 65536];
var state = goosemem::FixedArenaState { .. };
let arena = goosemem::fixed_arena(state, backing[..], 2);
let budget = goosemem::fixed_root_budget(arena);

let token, error = goosemem::try_fixed_append(arena, budget, "bounded input");
assert(error == goosemem::ARENA_OK);
let token_bytes, found = goosemem::fixed_view(arena, token);
assert(found);
```

The split representation is deliberate. Goose root owners cannot be returned
by value, and a root struct cannot begin with an unbound writable slice.
`FixedArenaState` is therefore the unique root cursor/metrics owner, while
`FixedArena` is a small capability borrowing both that state and the caller's
slice. Copying the capability shares one state; it cannot create independent
cursors over the same backing.

`fixed_arena` treats the exact slice length as physical and logical capacity.
To expose less than an array, pass a prefix such as `backing[..limit]`. It
aborts on repeated configuration or a non-positive identity because a failed
factory could not return a valid borrowed capability. Ordinary allocation and
budget exhaustion remain recoverable `ARENA_*` results and are failure-atomic.

The fixed API mirrors the bytes-only arena with `fixed_root_budget`,
`fixed_sub_budget`, `try_fixed_push`, `try_fixed_append`, `try_fixed_fill`,
`fixed_view`, and fixed metrics. `try_fixed_append` copies first-to-last; an
overlapping forward source has that deterministic behavior rather than
`memmove` behavior.

`fixed_rewind` moves only the logical cursor. Physical storage is never
resized, so Goose permits a live prefix slice to cross the helper. A view into
the rewound suffix is physically safe but logically expired; `fixed_view`
rejects its old span while it is out of range. Reusing that range can make the
numeric span validate again, but does not restore its former logical identity.
The caller must not write the backing or mutate public state behind the API.
Goose tracks lifetimes but does not enforce exclusive mutable borrowing.
For the same reason, the caller must not construct two active fixed arenas over
overlapping writable slices. `fixed_arena` is the supported constructor, but
Goose's current lack of field privacy makes this an API contract rather than a
sealed capability boundary.

In an eleven-run local test of one million 16-byte fills, fixed backing took
0.1338 s versus 0.1436 s for `ByteArena` and 0.1421 s for the raw fixed loop.
The small apparent speed advantage is benchmark noise/optimizer shape, not a
portable promise; the useful result is that the checked fixed API did not add a
measurable penalty. Peak RSS was 128.59 MiB fixed, 143.83 MiB growable, and
128.57 MiB raw fixed in separate processes. The roughly 15 MiB difference at
16 MiB of payload is evidence that the caller-backed form avoids the additional
committed growable data stack in this workload. Static backing still occupies
the binary's writable image and commits as touched; it is not free memory.

The fixed contract's only data stacks are its CLI parsing temporaries; the
fixed arena itself adds none. Ten Bend laws preserve backing identity/length
across every transition and distinguish logical suffix invalidation from
physical retention. The independent suite adds 735 checks, including compiler
rejection of escaping both the arena capability and a view.

## Offset-aligned byte reservation

Both arena representations can reserve zeroed storage at a power-of-two offset:

```goose
let reservation, error = goosemem::try_fixed_reserve_offset_aligned(
    arena,
    budget,
    24,  // payload bytes
    16,  // payload start is a multiple of 16 from arena byte zero
);
assert(error == goosemem::ARENA_OK);
assert(reservation.span.start % 16 == 0);
let payload, found = goosemem::fixed_view(arena, reservation.span);
assert(found);
```

The root-owned spelling is `try_reserve_offset_aligned`. Its fixed-backing
counterpart is `try_fixed_reserve_offset_aligned`. Both return an
`OffsetReservation` containing the payload `Span`, leading padding, total bytes
consumed, and requested alignment. Padding and payload are zeroed and both are
charged to the budget. Invalid or non-power-of-two alignments return
`ARENA_INVALID_ALIGNMENT`; negative sizes return `ARENA_INVALID_COUNT`.

The arithmetic avoids the overflow-prone `position + alignment - 1` formula.
It subtracts the cursor from the ceiling first, then separately verifies that
padding and payload fit. Tests cover `i64`-maximum sizes and the largest
positive signed power-of-two alignment without overflowing. A zero-sized
request consumes padding when needed to establish the requested offset; at an
already aligned cursor it is a successful no-op.

“Offset-aligned” is intentional. Goose packs structures, defines scalar and
aggregate storage with alignment one, permits unaligned loads/stores, and does
not expose a byte buffer's absolute address. The API therefore promises
`span.start % alignment == 0`, not absolute pointer alignment. A caller using
the offset for an FFI or GPU contract must separately establish the base
address guarantee in that external adapter.

This extraction does **not** manufacture typed values inside bytes. Goose has
no safe zero-copy `u8[:] -> T&` conversion: `bytes_of` is a read-only view in
the other direction, while `from_bytes` validates and copies into a new typed
owner. Keep native Goose data in typed arrays/pools. Use these reservations for
external wire/file layouts and write them through explicit endian-aware byte
encoders. A compile-fail fixture locks down the rejected reinterpretation.

Eleven runs of one million 16-byte, 16-offset-aligned reservations measured
0.1446 s, versus 0.1353 s for ordinary fixed fill and 0.1445 s for equivalent
manual alignment. Thus the checked API was about 1.069x ordinary fill and
effectively equal to hand-written alignment. The isolated fixed audit uses zero
data stacks and retains one bounds check at the dynamic backing write—the check
that protects the caller-supplied slice.

## Scratch scopes

For a lexically obvious temporary phase that does not need runtime nesting
checks, use the zero-tape direct path:

```goose
let mark = goosemem::direct_mark(bytes);
let temporary, error = goosemem::try_fill(bytes, budget, 1024, 0);
assert(error == goosemem::ARENA_OK);
consume(bytes, temporary);
assert(goosemem::direct_rewind(bytes, mark));
```

`DirectMark` checks arena identity, range, and mixed-mode use, but it carries no
serial tape. It is linear by convention: reusing a former direct mark cannot be
detected. A direct rewind is rejected while a checked scope is active.

For interpreter-driven, recursive, or otherwise runtime-shaped nesting, add an
optional checked owner:

```goose
var scratch = goosemem::ScratchRuntime { .. };
assert(goosemem::init_scratch(scratch, bytes, 16, 1));

let mark, begin_error = goosemem::begin_scratch(scratch, bytes);
assert(begin_error == goosemem::SCRATCH_OK);
let temporary, write_error = goosemem::try_fill(bytes, budget, 1024, 0);
assert(write_error == goosemem::ARENA_OK);
consume(bytes, temporary);
assert(goosemem::reset_scratch(scratch, bytes, mark));
```

Checked marks include arena identity, runtime identity, entry length, depth,
and a monotonic serial. They must end in LIFO order. `reset_scratch` restores
the exact entry length; `commit_scratch` retains bytes and closes the mark.
Outer-before-inner, stale, foreign, and repeated endings fail without changing
the arena or tape. Depth and serial exhaustion are ordinary blocked results.

`ScratchRuntime` owns the serial tape separately. A plain `ByteArena` therefore
still owns one data stack; only code declaring checked scratch pays for the
additional stack. Runtime identities are caller-assigned and must be unique
where marks might meet.

Rollback also makes the arena's location/identity distinction explicit. A
suffix `Span` is out of range after rollback and can describe different bytes
if the same offsets are reused later. Retain offsets only within their logical
lifetime and resolve slices at the point of use.

Goose recognizes a same-activation `let mark = bytes.len` followed by
`bytes.resize(mark)` as a compiler-balanced call. That property does not pass
through the `direct_rewind` helper: a live slice cannot cross such a
call. The verified library idiom is to retain a `Span`, call the helper, and
resolve a fresh slice afterward. Compile-fail fixtures lock down both this rule
and the prohibition on returning a slice from a dead arena.

Across two eleven-run local samples of one million scopes writing sixteen
temporary bytes, direct and checked modes were roughly 1.02-1.05x the raw
mark/resize loop. The latest medians were 0.01472 s raw, 0.01505 s direct,
and 0.01494 s checked. The small ordering difference is measurement noise;
this is a local microbenchmark, not a portable promise.

## Verification

```sh
make verify  # Bend, Goose checks/build, 4,357 acceptance checks, example
make audit   # optimizer, bounds-check, and data-stack report
make bench   # paired pool, arena, scratch, fixed-backing, and layout comparisons
```

The five Bend models check seventy-one laws. Sixteen cover fresh insertion, exact
resolution, capacity failure, one-time removal, same-slot reuse, stale
rejection, serial exhaustion, and pool metric transitions. Fourteen cover
delegated authority, zero-byte behavior, successful growth, atomic capacity
failure, foreign and expired budgets, invalid counts, arena metrics, and span
validation. Independent Python models perform 1,454 checks across fixed and
deterministic-randomized pool churn and arena growth cases, plus invalid-input
checks.

Twenty scratch laws cover checked nesting, rollback, commit, depth and serial
exhaustion, stale/foreign/out-of-order marks, mixed-mode rejection, direct
rewind, and metrics. The scratch oracle adds 729 checks, including the two
negative compiler fixtures.

Ten fixed-backing laws cover physical backing preservation, logical prefix and
suffix behavior across rewind, and failure paths. The fixed oracle adds 735
checks, including two lifetime compile-fail fixtures.

Eleven layout laws cover invalid alignment/size, padding and payload
backpressure, zero-sized behavior, exact cursor/padding accounting, zeroing,
and failure atomicity. Its independent suite adds 1,439 checks across both
arena representations, extreme arithmetic, packed versus explicitly padded
Goose layouts, and the rejected typed reinterpretation.

Bend proves the pure state model, not the separately handwritten Goose package.
The acceptance model bridges that boundary operationally; it is not a formal
equivalence proof.

## Downstream consumer evidence

Two independent programs now import this repository as a Goose path package:

- Gooserver uses a caller-owned fixed array for its generated carry-block
  plan, with `FixedArena` reserving the exact active prefix at 4 KiB offset
  boundaries. Its 1,234 acceptance/security checks and 74 benchmark-harness
  checks pass. The 16 MiB capacity plan and 16 data-stack audit did not change;
  the executable moved from 202,928 to 198,888 bytes, and the matched benchmark
  showed no performance or RSS regression signal.
- `ecslab` uses `Pool<Location>` as its external entity registry while dense
  archetype rows retain generation-safe handles. All 234 independent model
  checks pass. The reusable identity policy costs one additional data stack;
  peak RSS in the 250,000-entity query workload rose from 11.65 to about
  13.3 MiB. Hot iteration stayed in the same fast regime and was faster in the
  recorded runs because rows now carry serials directly instead of loading
  them indirectly through the location table.

These consumers need no server-specific API or escape hatch. They also do not
yet justify a shared page-pool abstraction: the server exercised fixed bytes,
whereas the ECS exercised typed identity.

## Current non-goals

- OS allocation, `malloc` compatibility, or a global allocator replacement;
- thread-safe shared mutation;
- persistence of handles across process restarts;
- dense live-only iteration;
- implicit ambient scratch storage;
- zero-copy typed placement inside byte storage; and
- page-chain, ECS, HTTP, or scheduler policy in the current slices.

The alignment spike and two-consumer reintegration gates are complete. The
result is an offset-layout primitive, not a typed allocator. Page pools remain
deferred until a real consumer demonstrates a common shape that the existing
pool and region APIs cannot express.
