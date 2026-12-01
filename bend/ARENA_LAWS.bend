# Contract for bounded byte growth, delegated budgets, spans, and metrics.

import Base
import ./arena_model.bend as Arena

law owner_delegates_only_child_authority:
  {Arena.delegate(Arena.Owner{}) == Arena.Child{} : Arena.Authority}

law child_cannot_regrant_owner_authority:
  {Arena.delegate(Arena.Child{}) == Arena.Child{} : Arena.Authority}

law foreign_authority_stays_foreign:
  {Arena.delegate(Arena.Foreign{}) == Arena.Foreign{} : Arena.Authority}

law zero_byte_allocation_with_room_is_successful_noop:
  for +metrics: Arena.Metrics
  for +peak: Bool
  {Arena.allocate(Arena.Usable{}, Arena.Enough{}, Arena.ZeroBytes{}, metrics, peak)
    == Arena.Accepted{metrics} : Arena.Allocation}

law zero_byte_allocation_at_limit_is_successful_noop:
  for +metrics: Arena.Metrics
  for +peak: Bool
  {Arena.allocate(Arena.Usable{}, Arena.Full{}, Arena.ZeroBytes{}, metrics, peak)
    == Arena.Accepted{metrics} : Arena.Allocation}

law growth_with_room_updates_use_and_allocation:
  for +used: Nat
  for +high: Nat
  for +blocked: Nat
  for +allocations: Nat
  for +invalid: Nat
  for +payload: Arena.Payload
  {Arena.allocate(
      Arena.Usable{}, Arena.Enough{}, Arena.PositiveBytes{},
      Arena.Counts{used, high, blocked, allocations, invalid, payload}, False{}
    ) == Arena.Accepted{
      Arena.Counts{1n+used, high, blocked, 1n+allocations, invalid, Arena.Present{}}
    } : Arena.Allocation}

law growth_to_new_peak_updates_high_water:
  for +used: Nat
  for +high: Nat
  for +blocked: Nat
  for +allocations: Nat
  for +invalid: Nat
  for +payload: Arena.Payload
  {Arena.allocate(
      Arena.Usable{}, Arena.Enough{}, Arena.PositiveBytes{},
      Arena.Counts{used, high, blocked, allocations, invalid, payload}, True{}
    ) == Arena.Accepted{
      Arena.Counts{1n+used, 1n+high, blocked, 1n+allocations, invalid, Arena.Present{}}
    } : Arena.Allocation}

law capacity_failure_preserves_use_allocation_and_payload:
  for +used: Nat
  for +high: Nat
  for +blocked: Nat
  for +allocations: Nat
  for +invalid: Nat
  for +payload: Arena.Payload
  for +peak: Bool
  {Arena.allocate(
      Arena.Usable{}, Arena.Full{}, Arena.PositiveBytes{},
      Arena.Counts{used, high, blocked, allocations, invalid, payload}, peak
    ) == Arena.CapacityBlocked{
      Arena.Counts{used, high, 1n+blocked, allocations, invalid, payload}
    } : Arena.Allocation}

law foreign_budget_preserves_store_and_counts_invalid:
  for +used: Nat
  for +high: Nat
  for +blocked: Nat
  for +allocations: Nat
  for +invalid: Nat
  for +payload: Arena.Payload
  for +room: Arena.Room
  for +count: Arena.Count
  for +peak: Bool
  {Arena.allocate(
      Arena.ForeignBudget{}, room, count,
      Arena.Counts{used, high, blocked, allocations, invalid, payload}, peak
    ) == Arena.Rejected{
      Arena.Counts{used, high, blocked, allocations, 1n+invalid, payload}
    } : Arena.Allocation}

law expired_budget_preserves_store_and_counts_invalid:
  for +used: Nat
  for +high: Nat
  for +blocked: Nat
  for +allocations: Nat
  for +invalid: Nat
  for +payload: Arena.Payload
  for +room: Arena.Room
  for +count: Arena.Count
  for +peak: Bool
  {Arena.allocate(
      Arena.Expired{}, room, count,
      Arena.Counts{used, high, blocked, allocations, invalid, payload}, peak
    ) == Arena.Rejected{
      Arena.Counts{used, high, blocked, allocations, 1n+invalid, payload}
    } : Arena.Allocation}

law negative_count_with_room_preserves_store_and_counts_invalid:
  for +used: Nat
  for +high: Nat
  for +blocked: Nat
  for +allocations: Nat
  for +invalid: Nat
  for +payload: Arena.Payload
  for +peak: Bool
  {Arena.allocate(
      Arena.Usable{}, Arena.Enough{}, Arena.InvalidBytes{},
      Arena.Counts{used, high, blocked, allocations, invalid, payload}, peak
    ) == Arena.Rejected{
      Arena.Counts{used, high, blocked, allocations, 1n+invalid, payload}
    } : Arena.Allocation}

law negative_count_at_limit_preserves_store_and_counts_invalid:
  for +used: Nat
  for +high: Nat
  for +blocked: Nat
  for +allocations: Nat
  for +invalid: Nat
  for +payload: Arena.Payload
  for +peak: Bool
  {Arena.allocate(
      Arena.Usable{}, Arena.Full{}, Arena.InvalidBytes{},
      Arena.Counts{used, high, blocked, allocations, invalid, payload}, peak
    ) == Arena.Rejected{
      Arena.Counts{used, high, blocked, allocations, 1n+invalid, payload}
    } : Arena.Allocation}

law valid_span_is_viewable:
  {Arena.viewable(Arena.InBounds{}) == True{} : Bool}

law invalid_span_is_not_viewable:
  {Arena.viewable(Arena.Outside{}) == False{} : Bool}
