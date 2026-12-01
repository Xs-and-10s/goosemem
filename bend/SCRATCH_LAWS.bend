# Contract for direct rollback and checked LIFO scratch scopes.

import Base
import ./scratch_model.bend as Scratch

law first_checked_begin_opens_outer_scope:
  {Scratch.begin(Scratch.DepthRoom{}, Scratch.NoScope{})
    == Scratch.Began{Scratch.OuterTop{}} : Scratch.BeginResult}

law nested_checked_begin_opens_inner_scope:
  {Scratch.begin(Scratch.DepthRoom{}, Scratch.OuterTop{})
    == Scratch.Began{Scratch.InnerTop{}} : Scratch.BeginResult}

law depth_exhaustion_preserves_tape:
  for +tape: Scratch.Tape
  {Scratch.begin(Scratch.DepthFull{}, tape)
    == Scratch.BeginBlocked{tape} : Scratch.BeginResult}

law serial_exhaustion_preserves_tape:
  for +tape: Scratch.Tape
  {Scratch.begin(Scratch.SerialFull{}, tape)
    == Scratch.BeginBlocked{tape} : Scratch.BeginResult}

law inner_rollback_restores_outer_and_entry_position:
  {Scratch.finish(Scratch.InnerTop{}, Scratch.InnerToken{}, Scratch.RollBack{})
    == Scratch.Ended{Scratch.OuterTop{}, Scratch.ScratchEntry{}} : Scratch.EndResult}

law inner_commit_restores_outer_and_keeps_current_position:
  {Scratch.finish(Scratch.InnerTop{}, Scratch.InnerToken{}, Scratch.Keep{})
    == Scratch.Ended{Scratch.OuterTop{}, Scratch.ScratchCurrent{}} : Scratch.EndResult}

law outer_rollback_closes_tape_and_restores_entry:
  {Scratch.finish(Scratch.OuterTop{}, Scratch.OuterToken{}, Scratch.RollBack{})
    == Scratch.Ended{Scratch.NoScope{}, Scratch.ScratchEntry{}} : Scratch.EndResult}

law outer_commit_closes_tape_and_keeps_current:
  {Scratch.finish(Scratch.OuterTop{}, Scratch.OuterToken{}, Scratch.Keep{})
    == Scratch.Ended{Scratch.NoScope{}, Scratch.ScratchCurrent{}} : Scratch.EndResult}

law outer_cannot_end_before_inner:
  {Scratch.finish(Scratch.InnerTop{}, Scratch.OuterToken{}, Scratch.RollBack{})
    == Scratch.EndInvalid{Scratch.InnerTop{}, Scratch.ScratchCurrent{}} : Scratch.EndResult}

law stale_inner_mark_cannot_end_outer:
  {Scratch.finish(Scratch.OuterTop{}, Scratch.InnerToken{}, Scratch.RollBack{})
    == Scratch.EndInvalid{Scratch.OuterTop{}, Scratch.ScratchCurrent{}} : Scratch.EndResult}

law foreign_mark_preserves_active_tape:
  for +tape: Scratch.Tape
  for +mode: Scratch.EndMode
  {Scratch.finish(tape, Scratch.ForeignToken{}, mode)
    == Scratch.EndInvalid{tape, Scratch.ScratchCurrent{}} : Scratch.EndResult}

law direct_rewind_succeeds_without_checked_scope:
  {Scratch.direct_rewind(Scratch.NoScope{})
    == Scratch.DirectRewound{Scratch.ScratchEntry{}} : Scratch.DirectResult}

law direct_rewind_is_rejected_during_outer_scope:
  {Scratch.direct_rewind(Scratch.OuterTop{})
    == Scratch.DirectRejected{Scratch.ScratchCurrent{}} : Scratch.DirectResult}

law direct_rewind_is_rejected_during_inner_scope:
  {Scratch.direct_rewind(Scratch.InnerTop{})
    == Scratch.DirectRejected{Scratch.ScratchCurrent{}} : Scratch.DirectResult}

law successful_begin_increments_depth_and_scope_count:
  for +depth: Nat
  for +high: Nat
  for +blocked: Nat
  for +scopes: Nat
  for +rollbacks: Nat
  for +commits: Nat
  for +invalid: Nat
  {Scratch.note_begin(
      Scratch.Counts{depth, high, blocked, scopes, rollbacks, commits, invalid}, False{}
    ) == Scratch.Counts{
      1n+depth, high, blocked, 1n+scopes, rollbacks, commits, invalid
    } : Scratch.Metrics}

law new_depth_peak_is_monotonic:
  for +depth: Nat
  for +high: Nat
  for +blocked: Nat
  for +scopes: Nat
  for +rollbacks: Nat
  for +commits: Nat
  for +invalid: Nat
  {Scratch.note_begin(
      Scratch.Counts{depth, high, blocked, scopes, rollbacks, commits, invalid}, True{}
    ) == Scratch.Counts{
      1n+depth, 1n+high, blocked, 1n+scopes, rollbacks, commits, invalid
    } : Scratch.Metrics}

law blocked_begin_changes_only_blocked_metric:
  for +depth: Nat
  for +high: Nat
  for +blocked: Nat
  for +scopes: Nat
  for +rollbacks: Nat
  for +commits: Nat
  for +invalid: Nat
  {Scratch.note_blocked(
      Scratch.Counts{depth, high, blocked, scopes, rollbacks, commits, invalid}
    ) == Scratch.Counts{
      depth, high, 1n+blocked, scopes, rollbacks, commits, invalid
    } : Scratch.Metrics}

law rollback_decrements_depth_and_increments_rollbacks:
  for +remaining: Nat
  for +high: Nat
  for +blocked: Nat
  for +scopes: Nat
  for +rollbacks: Nat
  for +commits: Nat
  for +invalid: Nat
  {Scratch.note_rollback(
      Scratch.Counts{1n+remaining, high, blocked, scopes, rollbacks, commits, invalid}
    ) == Scratch.Counts{
      remaining, high, blocked, scopes, 1n+rollbacks, commits, invalid
    } : Scratch.Metrics}

law commit_decrements_depth_and_increments_commits:
  for +remaining: Nat
  for +high: Nat
  for +blocked: Nat
  for +scopes: Nat
  for +rollbacks: Nat
  for +commits: Nat
  for +invalid: Nat
  {Scratch.note_commit(
      Scratch.Counts{1n+remaining, high, blocked, scopes, rollbacks, commits, invalid}
    ) == Scratch.Counts{
      remaining, high, blocked, scopes, rollbacks, 1n+commits, invalid
    } : Scratch.Metrics}

law invalid_end_changes_only_invalid_metric:
  for +depth: Nat
  for +high: Nat
  for +blocked: Nat
  for +scopes: Nat
  for +rollbacks: Nat
  for +commits: Nat
  for +invalid: Nat
  {Scratch.note_invalid(
      Scratch.Counts{depth, high, blocked, scopes, rollbacks, commits, invalid}
    ) == Scratch.Counts{
      depth, high, blocked, scopes, rollbacks, commits, 1n+invalid
    } : Scratch.Metrics}
