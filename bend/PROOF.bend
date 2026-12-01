import ./LAWS.bend as Laws
import ./model.bend as Pool

def Laws.fresh_insert_returns_resolving_handle():
  {==}

def Laws.capacity_failure_preserves_never_used_slot():
  {==}

def Nat.eq_self(+n: Nat) -> {
  Nat.is_eq(n, n) == True{} : Bool
}:
  match n:
    case 0n: {==}
    case 1n+pred: Nat.eq_self(pred)

def Laws.current_live_handle_resolves(serial):
  Nat.eq_self(serial)

def Laws.vacant_handle_is_rejected(serial):
  {==}

def Laws.current_remove_vacates_once(serial):
  %Equal.sym(
    Bool,
    Nat.is_eq(serial, serial),
    True{},
    Nat.eq_self(serial),
  ) : {
    Pool.remove_live(serial, _) == Pool.Removed{Pool.Vacant{serial}} : Pool.RemoveResult
  }
  {==}

def Laws.repeated_remove_is_unchanged(serial):
  {==}

def Laws.reuse_increments_serial(serial):
  {==}

def Laws.exhausted_serial_refuses_without_slot_change(serial):
  {==}

def Nat.succ_not_eq_self(+n: Nat) -> {
  Nat.is_eq(1n+n, n) == False{} : Bool
}:
  match n:
    case 0n: {==}
    case 1n+pred: Nat.succ_not_eq_self(pred)

def Laws.stale_handle_is_rejected_after_reuse(serial):
  Nat.succ_not_eq_self(serial)

def Laws.stale_remove_cannot_remove_replacement(serial):
  %Equal.sym(
    Bool,
    Nat.is_eq(1n+serial, serial),
    False{},
    Nat.succ_not_eq_self(serial),
  ) : {
    Pool.remove_live(1n+serial, _)
      == Pool.Unchanged{Pool.Live{1n+serial}} : Pool.RemoveResult
  }
  {==}

def Laws.replacement_handle_resolves(serial):
  Nat.eq_self(1n+serial)

def Laws.successful_insert_increments_live_and_allocations(live, high, blocked, allocations, releases, stale):
  {==}

def Laws.new_peak_increments_high_water(live, high, blocked, allocations, releases, stale):
  {==}

def Laws.blocked_insert_changes_only_blocked_metric(live, high, blocked, allocations, releases, stale):
  {==}

def Laws.successful_release_decrements_live_and_increments_releases(remaining, high, blocked, allocations, releases, stale):
  {==}

def Laws.stale_operation_changes_only_stale_metric(live, high, blocked, allocations, releases, stale):
  {==}
