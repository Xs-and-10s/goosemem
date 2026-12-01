# goosemem extraction inventory

Status: v0 extraction gates complete, 2026-12-01  
Source workspace: sibling `goosebend` experiments  
Compiler baseline: Goose v2026.4

Implementation update: the first five slices now exist in this repository.
`goosemem.goose` provides generation handles, a bounded typed `Pool<T>`, and an
alignment-one bounded `ByteArena` with delegated budgets, numeric spans, and
direct or checked scratch scopes. It also provides a caller-backed `FixedArena`
capability with a unique root cursor/metrics state. The four Bend models check
sixty laws and the independent suites perform 2,918 acceptance checks. The
alignment slice adds overflow-safe relative-offset reservation for both arenas;
all five Bend models now check seventy-one laws and the suites perform 4,357
acceptance checks. Goose forbids nesting
root owners by value, so the pool
cannot literally contain stdlib `slot_pool<T>`. It keeps the same LIFO
slot/free-list mechanics in one ergonomic root owner and adds signed serial
occupancy, bounds, checked removal, and metrics. See [`README.md`](README.md).

## Decision

`goosemem` should begin as a small policy layer over Goose-owned memory, not as
a replacement heap and not as a second copy of Goose's standard library.

Version 0 should extract five things:

1. bounded byte arenas;
2. explicit scratch scopes with rollback and commit;
3. opaque `(slot, serial)` handles;
4. bounded, occupancy-aware typed pools informed by `slot_pool<T>`; and
5. uniform capacity, current-use, peak-use, and blocked-operation metrics.

The existing labs and completed adaptation spikes support that boundary.
Alignment is intentionally an offset-layout service, not a general typed raw
allocator: current Goose values have language alignment one and cannot be
zero-copy reinterpreted from writable bytes.

## Charter

`goosemem` manages storage whose owner and maximum size are visible to the
program. It must preserve these rules:

- no hidden OS allocation or implicit growth beyond a declared limit;
- storage ownership remains with a lexical or root Goose owner;
- exhaustion is an ordinary result and leaves logical state unchanged;
- scratch memory cannot escape its scope;
- pool slots are stable locations, never durable identities;
- identities that cross a phase boundary use a slot and serial;
- freeing or rewinding invalidates the corresponding logical lifetime;
- every bounded store can report capacity, current use, peak use, and blocked
  operations; and
- hot paths may use phase-bounded borrows, but public long-lived references are
  handles.

It should remain possible to use the library in a server, game, database,
compiler, or interpreter. HTTP policy, ECS policy, and Goo syntax do not belong
in the core package.

## Status vocabulary

| Status | Meaning |
|---|---|
| **Implemented v0** | Extracted into this repository with Bend, Goose, oracle, audit, and benchmark evidence. |
| **Extract v0** | The semantics are repeated and law-backed; normalize the implementation now. |
| **Adapt v0** | The underlying mechanism is proven, but its reusable API or backing representation needs a focused test. |
| **Candidate v1** | Useful and evidenced, but not needed to validate the smallest package. |
| **Consumer** | Validates `goosemem`; it should depend on the library rather than live inside it. |
| **Exclude** | Application or operating-system policy, not a memory primitive. |

## Inventory summary

| Candidate | Status | Proposed module | Primary evidence | Main extraction issue |
|---|---|---|---|---|
| Slot/serial identity | **Implemented v0** | package entry, later separable as `goosemem.handle` | `signallab`, `regionlab`, `swaplab`, `ecslab`, `columnlab` | Uses `(-1, 0)` invalid sentinel and refuses serial wrap. |
| Occupancy-aware bounded typed pool | **Implemented v0** | package entry, later separable as `goosemem.pool` | `poollab`, `signallab`, `ecslab` | Root nesting prevents a direct stdlib wrapper; one root owner uses signed serial state for occupancy and identity. |
| Bounded byte arena | **Implemented v0** | package entry, later separable as `goosemem.arena` | `arenalab`, `regionlab` | Root-owned grow-shrink storage and caller-backed fixed storage share the budget/span contract. |
| Caller-backed fixed arena | **Implemented v0** | package entry | fixed-backing adaptation spike | A root `FixedArenaState` plus borrowed capability avoids divergent cursor copies and adds no data stack. |
| Scratch mark/reset/commit | **Implemented v0** | package entry, later separable as `goosemem.scratch` | `arenalab` | Zero-tape direct marks coexist with an optional separately owned checked LIFO serial tape. |
| Delegated sub-budget | **Implemented v0** | package entry | `arenalab` | Caller-assigned arena identity prevents cross-arena use; ceilings are absolute and monotone. |
| Failure-atomic bulk append | **Implemented v0** | package entry | `arenalab` | Complete writes are preflighted and return a numeric span plus error code. |
| Common usage/high-water counters | **Implemented v0 for pool/both arenas/scratch** | embedded fields | `arenalab`, `regionlab`, `columnlab`, response labs | Capacity failures count as blocked; malformed/stale work has separate diagnostics. |
| Offset alignment and checked size arithmetic | **Implemented v0** | package entry | `layoutlab`, `planlab`, alignment spike | Relative power-of-two offsets are failure-atomic and overflow-safe; absolute pointer alignment and typed reinterpretation are explicitly excluded. |
| Fixed page pool and page chains | **Candidate v1** | `goosemem.pages` | `regionlab`, `responselab`, `segmentlab`, `replylab`, `columnlab` | Several policies exist: byte pages, lane pages, linked chains, and page maps. Extract only their common lifecycle after v0. |
| Coalesced variable-span allocator | **Candidate v1, probably specialized** | undecided | `swaplab`, `columnlab` map spans | External fragmentation is real; fixed pages are a safer general default. |
| Fixed ring/queue storage | **Candidate v1** | `goosemem.ring` | `batchlab`, `fairlab`, `responselab` | Queue scheduling and waiter policy must stay outside the container. |
| Dense live-index/sparse-set helper | **Candidate v1** | `goosemem.sparse_set` | `poollab`, `signallab`, `ecslab` | Needs a generic invariant and removal API before extraction. |
| Fixed hashmap | **Defer to a separate experiment** | not yet chosen | `maplab` | Goose dictionary behavior was measured, but no reusable bounded map was built or proved. |
| Page-backed dynamic columns | **Consumer / possible later package** | not core | `columnlab`, `schemalab` | Typed schema, row publication, and scan generation are data-system concerns. |
| ECS/archetype store | **Consumer** | not core | `ecslab`, `columnlab`, `schemalab` | Use as the second independent integration after the server. |
| Response segments and gather lists | **Consumer** | not core | `responselab`, `segmentlab`, `replylab` | HTTP ownership and partial-write policy are server-specific. |
| Timer wheel and reactor queues | **Consumer** | not core | `timerlab`, `fairlab`, `reactorlab` | Scheduling, fairness, and callbacks are not allocation primitives. |
| Memory-plan equations | **Consumer with reusable vocabulary** | perhaps future `goosemem.plan` | `planlab`, `configgenlab` | Plans compose application-specific record sizes and concurrency assumptions. |
| OS virtual-memory mapping, `malloc`, TLS allocators | **Exclude** | none | outside the Goose labs | Would violate the initial caller-owned, deterministic scope. |
| Global allocator replacement | **Exclude** | none | none | Goose already has explicit ownership and data-stack mechanisms. |
| Implicit per-function scratch | **Exclude** | none | negative conclusion from `arenalab` | Hides reentrancy, suspension, nesting, and peak-use costs. |

## Extraction cards

### 1. API-opaque generation handles — Implemented v0

Canonical value:

```goose
struct Handle {
    slot:   i64,
    serial: i64,
}
```

Evidence:

- [`signallab`](../goosebend/signallab/README.md) proves current-handle
  resolution, disconnect idempotence, replacement generation, stale rejection,
  and stale-disconnect safety.
- [`regionlab`](../goosebend/regionlab/README.md) applies the same identity to
  dynamically allocated regions.
- [`swaplab`](../goosebend/swaplab/README.md) demonstrates why both resources
  and leases require independent generation identities.
- [`ecslab`](../goosebend/ecslab/README.md) and
  [`columnlab`](../goosebend/columnlab/README.md) combine handles with movable
  dense data and recycled physical storage.

Required v0 behavior:

- an invalid handle is constructible without naming slot zero;
- `resolve` checks bounds, live state, and exact serial equality;
- release invalidates the current handle before the slot can be reused;
- reuse advances the serial before publishing the replacement;
- a stale release is a false result and cannot release the replacement; and
- serial exhaustion is explicit. Version 0 should reject reuse at the maximum
  serial rather than wrap and recreate an old identity.

The package exposes `invalid_handle`, `same_handle`, and `is_valid` so normal
consumers do not need to depend on the representation. Goose has no field
privacy yet, so the pair remains visible and API opacity is conventional rather
than an isolation boundary.

### 2. Bounded typed pool — Implemented v0

Goose v2026.4 already ships `slot_pool<T>`. It provides stable slots, a LIFO
free list, and high-water retention. It deliberately does **not** track
occupancy, double-free errors, generations, or a maximum slot count. The first
prototype attempted to wrap it.

Goose root owners cannot be nested by value. A wrapper holding `slot_pool<T>&`
compiled in principle but would force every consumer to declare and coordinate
two owners. The implemented `Pool<T>` instead retains the small stdlib
slot/free-list algorithm inside one root owner and adds bounded identity policy.
This is an enriched alternative for identity-bearing storage, not a replacement
for raw `slot_pool<T>`.

Evidence:

- [`poollab`](../goosebend/poollab/README.md) establishes allocation order,
  LIFO reuse, retained peak storage, and the stable-location/not-stable-identity
  result.
- [`signallab`](../goosebend/signallab/README.md) supplies the missing
  generation semantics.
- [`ecslab`](../goosebend/ecslab/README.md) shows that public identity can stay
  stable while dense rows move.

Directional API:

```text
init(pool, max_items) -> bool
try_insert(pool, value) -> Handle, error_code
resolves(pool, handle) -> bool
get(pool, handle) -> T&?
try_remove(pool, handle) -> bool
stats(pool) -> PoolStats
```

Signed serial state folds occupancy and generation into one parallel array:
positive is live, the corresponding negative value is vacant, and zero is
never published. This removed one data stack without weakening handle checks.
Iteration over `items` still includes vacant slots. A later dense-live index is
optional and should not burden the minimal pool.

The verified package has sixteen Bend laws, 727 acceptance checks, and a paired
churn benchmark. In an eleven-run local sample, the checked pool was 1.42x the
runtime of raw `slot_pool`; the extra work buys bounds, stale-handle rejection,
double-remove detection, serial exhaustion, and metrics.

### 3. Bounded byte arena — Implemented v0

[`arenalab`](../goosebend/arenalab/README.md) proves an application-level
limit over a root-owned grow-shrink `u8` array. [`regionlab`](../goosebend/regionlab/README.md)
proves lexical non-escape and root grouping, and demonstrates bounded pages for
runtime-created logical regions.

The root-owned v0 retains the representation already proved by the lab: one
grow-shrink `u8` array with an immutable application ceiling. The completed
adaptation spike also supports the stricter physical form:

```text
caller-owned bytes -> arena view -> checked bump allocations
```

The comparison now includes:

1. a fixed caller buffer borrowed as mutable arena backing; and
2. a root-owned grow-shrink byte array with an immutable application ceiling.

Both representations preserve the implemented logical contract:

```text
used <= limit <= physical_capacity
failed allocation changes neither used length nor visible bytes
reset/rewind never moves below the authorized mark
all returned views are contained by the arena lifetime
```

Directional operations:

```text
init(backing or owner, limit) -> Arena
root_budget(arena) -> Budget
sub_budget(arena, parent, additional) -> Budget
try_push(arena, budget, byte) -> Span, error_code
try_append(arena, budget, bytes) -> Span, error_code
try_fill(arena, budget, count, byte) -> Span, error_code
view(arena, span) -> u8[:], bool
used() / remaining() / high_water() / blocked()
```

`Span { start, len }` should be the durable locator while the arena may grow.
Slices are phase-bounded views. This repeats the successful route, swap, and
column pattern: store offsets in long-lived metadata, resolve a slice only for
the operation that consumes it.

The implementation distinguishes capacity backpressure from malformed work:
only `ARENA_AT_CAPACITY` increments `blocked`; foreign/expired budgets and
negative counts increment `invalid_ops`. Zero-byte operations are successful
no-ops and do not inflate allocation metrics. Fourteen Bend laws and 727
independent acceptance checks cover these transitions. In an eleven-run local
bulk-write comparison, checked growth was 1.043x the direct bounded baseline.

#### Caller-backed result

`FixedArenaState` is a unique root owner for the cursor and metrics;
`FixedArena` borrows that state and the caller's exact `u8[:]`. Goose rejects
either capability or view escaping the backing lifetime. Capability copies
share one root state, avoiding divergent cursors over the same bytes.

The passed slice length is both physical and logical capacity, so the API makes
no false claim about an application limit being inline storage. A caller can
expose a smaller prefix deliberately. `fixed_rewind` changes only logical use;
physical bytes never resize, allowing a live retained-prefix view to cross the
helper. Rewound suffix spans are logically invalid even though their bytes
remain physically addressable.

Ten additional Bend laws and 735 acceptance checks cover backing preservation,
failure paths, rewind/view behavior, randomized oracle equivalence, and two
compiler lifetime rejections. At 16 MiB of written payload, the local
eleven-run sample measured fixed/growable runtime at 0.932x (fixed was slightly
faster, not a portable promise) and peak RSS at 128.59/143.83 MiB. The fixed
arena itself adds no Goose data stack.

### 4. Scratch scopes — Implemented v0

Two mechanisms are implemented:

- `DirectMark` plus `direct_rewind` supplies a zero-tape path for lexically
  obvious phases; and
- `ScratchRuntime` owns an optional checked LIFO serial tape for interpreter,
  recursive, or otherwise runtime-shaped nesting.

The implementation preserves the required behavior from
[`arenalab`](../goosebend/arenalab/README.md):

- nested checked scopes end in LIFO order;
- rollback restores the exact entry position in constant time;
- commit retains the current position and closes the mark;
- an outer mark cannot end while an inner mark is live;
- a stale mark cannot end a later scope at the same byte position; and
- direct rewind is refused while a checked scope is active.

The direct path checks arena identity and range but has no serial tape, so mark
reuse is linear by convention. The checked runtime is a separate root owner;
plain `ByteArena` therefore retains one data stack. Checked marks bind arena
identity, runtime identity, entry length, depth, and serial, with a caller-
chosen maximum depth.

Goose's compiler-balanced effect requires `let mark = bytes.len` and
`bytes.resize(mark)` in the same activation. That effect does not compose
through `direct_rewind`. The verified reusable pattern carries a numeric span
across a helper and resolves a fresh slice afterward. A negative fixture locks
down rejection of a live prefix slice across that helper.

No implicit ambient scratch is part of v0. A program may pass a convenient
scratch capability through a context, but every use remains syntactically and
semantically scoped. Twenty Bend laws, 729 fixed/randomized executable checks,
and two negative compiler fixtures cover the transition and lifetime contract.
Across two eleven-run local million-scope samples, both scratch paths remained
within roughly 1.02-1.05x the raw mark/resize loop.

### 5. Delegated budgets and failure atomicity — Implemented v0

The reusable capability rule from `arenalab` is:

```text
child ceiling = min(parent ceiling, current use + delegated amount)
```

A child may consume less authority but cannot raise the owner's limit. The
budget carries the arena identity so it cannot authorize another store.

Bulk operations preflight their entire byte count and alignment padding before
writing. A failed append must not publish a prefix. This is necessary for
parsers, codecs, network ingress, and generated views that may retry after
backpressure.

### 6. Metrics — Implemented v0 for pool, both arenas, and scratch

The labs repeatedly maintain equivalent values under different names. Normalize
the vocabulary:

| Metric | Definition |
|---|---|
| `capacity` | Declared maximum logical items or bytes. |
| `current` | Currently live/used items or bytes. |
| `high_water` | Maximum observed `current`; never decreases. |
| `blocked` | Operations rejected for capacity or delegated-budget exhaustion. |
| `allocations` | Successful logical allocations, including reused slots. |
| `releases` | Successful logical releases or scope rollbacks. |

Stale-handle errors and invalid-mark errors should be separate diagnostics,
not counted as capacity backpressure. Metrics must be optional to read but not
optional to update in the checked v0 API; otherwise the server memory planner
cannot compare predictions with observed peaks.

### 7. Offset alignment and arithmetic — Implemented v0

[`layoutlab`](../goosebend/layoutlab/README.md) measured real AoS/SoA strides
and [`planlab`](../goosebend/planlab/README.md) proved application memory
equations. The adaptation spike tested whether they justified an aligned
heterogeneous bump allocator.

The stable result is narrower and more honest:

- only supported nonzero power-of-two alignments are accepted;
- padding is the minimum required to reach the alignment;
- `padding + size` cannot overflow;
- a rejected request does not advance the cursor;
- a successful span lies fully inside the backing; and
- zero-sized reservations have one documented behavior; and
- the promise is relative to arena byte zero, not to an unobservable base
  address.

`try_reserve_offset_aligned` and its fixed-backing counterpart zero both
padding and payload, charge both against the delegated budget, and return an
`OffsetReservation`. The arithmetic avoids `position + alignment - 1`; it
checks available capacity before adding padding and size. Extreme `i64` tests
cover maximum size and the largest signed power-of-two alignment.

The typed-placement hypothesis was rejected for current Goose. Structs are
packed by default, generated scalar and aggregate accesses have alignment one,
and unaligned loads/stores are supported. `bytes_of` only exposes a read-only
typed-to-byte view; `from_bytes` verifies and copies into a new typed owner.
There is no safe zero-copy `u8[:] -> T&`, and a compile-fail fixture preserves
that boundary. Native data should use typed arrays/pools; byte arenas should
encode external formats explicitly.

Eleven Bend laws and 1,439 acceptance checks cover the policy across both arena
representations. Runtime layout checks observe 9 bytes for `{u8, i64}` and 16
with explicit `pad`. The isolated fixed audit uses zero data stacks and retains
one dynamic backing bounds check. At one million 16-byte reservations, checked
alignment was 1.069x ordinary fill and 1.000x the equivalent manual alignment
loop in the local eleven-run sample.

## v1 candidates

### Fixed page pool

This is the strongest next extraction after v0. `regionlab` removes external
fragmentation by chaining fixed pages; response labs reclaim page chains after
partial writes; `columnlab` uses stable physical pages behind a logical page
map. Common lifecycle semantics are ready, but page size, payload type, chain
versus map, and logical-contiguity promises are still policy choices.

The v1 core should probably provide only typed/fixed pages, free-page reuse,
capacity metrics, and generation-safe ownership. Linked chains and indexed page
maps can then be separate adapters.

### Fixed rings

Many labs use bounded rings, but their admission and fairness rules differ.
A later container may provide storage and head/tail operations only. It must not
encode scheduler quota, HTTP interest, retry, or wakeup policy.

### Dense live indexes / sparse sets

Sparse pool scans became increasingly expensive as occupancy fell in
`poollab`. Signals and ECS already maintain dense iteration order. A reusable
helper is promising after the pool API stabilizes, especially for games, but
its swap-removal and handle-repair contract deserves its own laws.

## Explicit non-goals for v0

- general-purpose `malloc`/`free` compatibility;
- obtaining memory from the OS;
- replacing Goose data stacks or `slot_pool<T>`;
- garbage collection or reference counting;
- thread-safe shared mutation;
- durable/persistent handles across process restarts;
- arbitrary reallocating variable-size objects;
- HTTP response ownership, timer scheduling, ECS queries, or database indexes;
- hidden default arenas; and
- choosing application capacities.

The consumer chooses backing storage, limits, and exhaustion policy. The
library guarantees checked transitions inside those choices.

## Bend law set for the extracted core

The initial `goosemem` law suite should consolidate, not copy blindly, the
existing lab laws.

### Arena laws

1. successful growth stays within owner and delegated ceilings;
2. delegation never increases authority;
3. a budget from one arena cannot authorize another;
4. failed single growth preserves cursor and bytes;
5. failed bulk growth preserves cursor and bytes;
6. successful allocation returns an in-bounds span;
7. high-water is monotonic and at least current use; and
8. reset cannot exceed or precede its valid boundary.

### Scratch laws

1. begin records the current cursor;
2. scratch growth preserves the durable prefix;
3. rollback restores the entry cursor;
4. commit retains the exit cursor;
5. marks close in LIFO order;
6. a stale mark is rejected without state change; and
7. a live prefix slice cannot cross the library rewind helper; use a span and
   reborrow after the call; and
8. direct rewind is rejected while checked scratch is active.

### Pool and handle laws

1. insertion with room returns a live resolving handle;
2. insertion at capacity fails without state change;
3. removing a live handle decrements live count exactly once;
4. removing a stale handle changes nothing;
5. reuse increments the serial;
6. an old handle never resolves to the replacement;
7. the replacement handle resolves;
8. double removal is harmless and observable as false;
9. high-water is monotonic and bounded by capacity; and
10. serial exhaustion never wraps to a previously valid identity.

### Offset-layout laws

1. invalid alignment and size are atomic invalid operations;
2. insufficient padding or payload room is atomic backpressure;
3. aligned zero-size reservation is a no-op;
4. unaligned zero-size reservation consumes only the required padding;
5. successful positive reservation consumes exactly padding plus payload;
6. every successful start is offset-aligned; and
7. success zeroes published bytes without changing blocked/invalid counts.

Bend proves the pure state machines. Independent executable tests must still
bridge those laws to the Goose implementation, as the labs have done.

## Verification matrix

Every v0 module should pass four levels:

| Level | Requirement |
|---|---|
| Bend | Pure transition laws check with the pinned toolchain. |
| Goose | `goose check` and AOT build for package tests and examples. |
| Oracle | Deterministic and randomized tests compare against an independent small model. |
| Audit | Generated layout, retained bounds checks, data-stack count, RSS, and high-water behavior are recorded. |

Required negative fixtures include:

- returning a view into a dead lexical owner;
- retaining a live prefix slice across the rewind helper;
- using a stale pool handle after same-slot reuse;
- double removal;
- ending scratch marks out of order;
- bulk append one byte past capacity;
- delegated growth one byte past its ceiling;
- serial exhaustion;
- extreme alignment/size arithmetic without overflow; and
- attempted byte-to-typed-reference reinterpretation.

## Proposed repository shape

```text
goosemem/
  goosemem.goose          current handle/pool/arena package entry
  bend/
    model.bend
    LAWS.bend
    PROOF.bend
    arena_model.bend
    ARENA_LAWS.bend
    ARENA_PROOF.bend
    scratch_model.bend
    SCRATCH_LAWS.bend
    SCRATCH_PROOF.bend
    fixed_model.bend
    FIXED_LAWS.bend
    FIXED_PROOF.bend
    layout_model.bend
    LAYOUT_LAWS.bend
    LAYOUT_PROOF.bend
  tests/
    test_goosemem.py
    test_arena.py
    test_scratch.py
    test_fixed.py
    test_layout.py
    pool_contract.goose
    pool_bench.goose
    benchmark.py
    arena_contract.goose
    arena_bench.goose
    arena_benchmark.py
    scratch_contract.goose
    scratch_borrow.goose
    scratch_bench.goose
    scratch_benchmark.py
    fixed_contract.goose
    fixed_borrow.goose
    fixed_bench.goose
    fixed_benchmark.py
    layout_contract.goose
    layout_fixed_audit.goose
    layout_bench.goose
    layout_benchmark.py
    fixtures/
      scratch_escape.goose
      live_prefix_across_helper.goose
      fixed_arena_escape.goose
      fixed_view_escape.goose
      typed_byte_reinterpret.goose
  examples/
    basic.goose
  README.md
  Makefile
```

Layout remains in the package entry for v0; split a `goosemem.layout` module
only when package growth or independent consumers justify the extra surface.

## Extraction order and gates

1. **Handle model — complete.** Same-slot reuse cannot resolve or remove
   through an old handle, and serials refuse wrap.
2. **Bounded typed pool — complete.** One generic root owner supplies capacity,
   signed serial occupancy, checked removal, metrics, and randomized oracle
   equivalence.
3. **Bytes-only arena — complete.** Budgeted append/fill uses alignment one;
   recoverable failures are atomic and metrics match the independent model.
4. **Scratch — complete.** A direct rollback helper and separately owned
   bounded checked mark tape pass non-escape, borrow, nested, stale, oracle,
   audit, and benchmark gates.
5. **Caller-backing spike — complete.** `FixedArenaState` plus a borrowed
   `FixedArena` capability passes law, lifetime, oracle, audit, RSS, and
   benchmark gates without confusing logical and physical capacity.
6. **Alignment spike — complete.** Relative-offset reservation passes
   arithmetic, law, oracle, layout, stack, and benchmark gates. Typed placement
   was rejected because current Goose has alignment-one packed values and no
   safe writable byte reinterpretation.
7. **Server reintegration — complete.** The generated server now gives its
   planned carry-block array to `FixedArena` and reserves the exact active
   prefix at 4 KiB offset boundaries. All 1,234 demo/inherited checks and 74
   benchmark checks remain green; the 16 MiB plan and 16-stack audit are
   unchanged, and the matched benchmark found no regression signal.
8. **Independent ECS consumer — complete.** `ecslab` now uses
   `Pool<Location>` for external identity and stores generation-safe handles in
   dense archetype rows. All 234 oracle checks remain green. The reusable
   policy adds one data stack and raised observed peak RSS from 11.65 to about
   13.3 MiB; hot query iteration remained fast.
9. **v1 decision — complete for current evidence.** Do not extract a page pool
   yet. The server needed fixed byte-region policy while ECS needed typed
   identity policy; neither consumer required a shared page-chain abstraction.

## Source map

| Mechanism | Implementation | Laws/tests |
|---|---|---|
| Arena limits, budgets, atomic append, scratch marks | [`arenalab/goose/arenalab.goose`](../goosebend/arenalab/goose/arenalab.goose) | [`arenalab/bend/LAWS.bend`](../goosebend/arenalab/bend/LAWS.bend), [`arenalab/tests`](../goosebend/arenalab/tests) |
| Lexical regions and dynamic page regions | [`regionlab/goose/regionlab.goose`](../goosebend/regionlab/goose/regionlab.goose) | [`regionlab/bend/LAWS.bend`](../goosebend/regionlab/bend/LAWS.bend), [`regionlab/tests`](../goosebend/regionlab/tests) |
| Stdlib pool lifecycle and performance | [`poollab/goose/poollab.goose`](../goosebend/poollab/goose/poollab.goose) | [`poollab/tests`](../goosebend/poollab/tests) |
| Handle/identity state machine | [`signallab/goose/signallab.goose`](../goosebend/signallab/goose/signallab.goose) | [`signallab/bend/LAWS.bend`](../goosebend/signallab/bend/LAWS.bend), [`signallab/tests`](../goosebend/signallab/tests) |
| Page reclamation and page-map spans | [`columnlab/goose/columnlab.goose`](../goosebend/columnlab/goose/columnlab.goose) | [`columnlab/bend/LAWS.bend`](../goosebend/columnlab/bend/LAWS.bend), [`columnlab/tests`](../goosebend/columnlab/tests) |
| Identity with movable dense data | [`ecslab/goose/ecslab.goose`](../goosebend/ecslab/goose/ecslab.goose) | [`ecslab/bend/LAWS.bend`](../goosebend/ecslab/bend/LAWS.bend), [`ecslab/tests`](../goosebend/ecslab/tests) |
| Publication, leases, coalesced spans | [`swaplab/goose/swaplab.goose`](../goosebend/swaplab/goose/swaplab.goose) | [`swaplab/bend/LAWS.bend`](../goosebend/swaplab/bend/LAWS.bend), [`swaplab/tests`](../goosebend/swaplab/tests) |
| Application memory equations | [`planlab/goose/planlab.goose`](../goosebend/planlab/goose/planlab.goose) | [`planlab/bend/LAWS.bend`](../goosebend/planlab/bend/LAWS.bend), [`planlab/tests`](../goosebend/planlab/tests) |
| Page-backed response ownership | [`responselab`](../goosebend/responselab/README.md), [`segmentlab`](../goosebend/segmentlab/README.md), [`replylab`](../goosebend/replylab/README.md) | Each lab contains Bend laws, an independent test model, memory measurements, and benchmarks. |

## Immediate next action

The extraction and two-consumer gates are complete. Keep page pools out of v0:
there is no common consumer shape yet. The next bounded step is release
hygiene—initialize/version the standalone repository, pin a remote package
reference when one exists, and add a tiny downstream smoke matrix for the
server and ECS imports. Extract another mechanism only when a third consumer
cannot be expressed cleanly with the existing pool and region APIs.
