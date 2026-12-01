import Base
import ./model.bend as Pool

law fresh_insert_returns_resolving_handle:
  result: Pool.InsertResult = Pool.insert(Pool.Room{}, Pool.MayAdvance{}, Pool.NeverUsed{})
  {result == Pool.Inserted{Pool.Live{1n}, Pool.Token{1n}} : Pool.InsertResult}

law capacity_failure_preserves_never_used_slot:
  {Pool.insert(Pool.Full{}, Pool.MayAdvance{}, Pool.NeverUsed{})
    == Pool.Refused{Pool.NeverUsed{}, Pool.AtCapacity{}} : Pool.InsertResult}

law current_live_handle_resolves:
  for +serial: Nat
  {Pool.resolve(Pool.Live{serial}, Pool.Token{serial}) == True{} : Bool}

law vacant_handle_is_rejected:
  for +serial: Nat
  {Pool.resolve(Pool.Vacant{serial}, Pool.Token{serial}) == False{} : Bool}

law current_remove_vacates_once:
  for +serial: Nat
  {Pool.remove(Pool.Live{serial}, Pool.Token{serial})
    == Pool.Removed{Pool.Vacant{serial}} : Pool.RemoveResult}

law repeated_remove_is_unchanged:
  for +serial: Nat
  {Pool.remove(Pool.Vacant{serial}, Pool.Token{serial})
    == Pool.Unchanged{Pool.Vacant{serial}} : Pool.RemoveResult}

law reuse_increments_serial:
  for +serial: Nat
  {Pool.insert(Pool.Full{}, Pool.MayAdvance{}, Pool.Vacant{serial})
    == Pool.Inserted{Pool.Live{1n+serial}, Pool.Token{1n+serial}} : Pool.InsertResult}

law exhausted_serial_refuses_without_slot_change:
  for +serial: Nat
  {Pool.insert(Pool.Full{}, Pool.Exhausted{}, Pool.Vacant{serial})
    == Pool.Refused{Pool.Vacant{serial}, Pool.SerialExhausted{}} : Pool.InsertResult}

law stale_handle_is_rejected_after_reuse:
  for +serial: Nat
  {Pool.resolve(Pool.Live{1n+serial}, Pool.Token{serial}) == False{} : Bool}

law stale_remove_cannot_remove_replacement:
  for +serial: Nat
  {Pool.remove(Pool.Live{1n+serial}, Pool.Token{serial})
    == Pool.Unchanged{Pool.Live{1n+serial}} : Pool.RemoveResult}

law replacement_handle_resolves:
  for +serial: Nat
  {Pool.resolve(Pool.Live{1n+serial}, Pool.Token{1n+serial}) == True{} : Bool}

law successful_insert_increments_live_and_allocations:
  for +live: Nat
  for +high: Nat
  for +blocked: Nat
  for +allocations: Nat
  for +releases: Nat
  for +stale: Nat
  before: Pool.Metrics = Pool.Counts{live, high, blocked, allocations, releases, stale}
  {Pool.note_insert(before, False{})
    == Pool.Counts{1n+live, high, blocked, 1n+allocations, releases, stale} : Pool.Metrics}

law new_peak_increments_high_water:
  for +live: Nat
  for +high: Nat
  for +blocked: Nat
  for +allocations: Nat
  for +releases: Nat
  for +stale: Nat
  before: Pool.Metrics = Pool.Counts{live, high, blocked, allocations, releases, stale}
  {Pool.note_insert(before, True{})
    == Pool.Counts{1n+live, 1n+high, blocked, 1n+allocations, releases, stale} : Pool.Metrics}

law blocked_insert_changes_only_blocked_metric:
  for +live: Nat
  for +high: Nat
  for +blocked: Nat
  for +allocations: Nat
  for +releases: Nat
  for +stale: Nat
  before: Pool.Metrics = Pool.Counts{live, high, blocked, allocations, releases, stale}
  {Pool.note_blocked(before)
    == Pool.Counts{live, high, 1n+blocked, allocations, releases, stale} : Pool.Metrics}

law successful_release_decrements_live_and_increments_releases:
  for +remaining: Nat
  for +high: Nat
  for +blocked: Nat
  for +allocations: Nat
  for +releases: Nat
  for +stale: Nat
  before: Pool.Metrics = Pool.Counts{1n+remaining, high, blocked, allocations, releases, stale}
  {Pool.note_release(before)
    == Pool.Counts{remaining, high, blocked, allocations, 1n+releases, stale} : Pool.Metrics}

law stale_operation_changes_only_stale_metric:
  for +live: Nat
  for +high: Nat
  for +blocked: Nat
  for +allocations: Nat
  for +releases: Nat
  for +stale: Nat
  before: Pool.Metrics = Pool.Counts{live, high, blocked, allocations, releases, stale}
  {Pool.note_stale(before)
    == Pool.Counts{live, high, blocked, allocations, releases, 1n+stale} : Pool.Metrics}
