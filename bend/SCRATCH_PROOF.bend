import ./SCRATCH_LAWS.bend as Laws

def Laws.first_checked_begin_opens_outer_scope():
  {==}

def Laws.nested_checked_begin_opens_inner_scope():
  {==}

def Laws.depth_exhaustion_preserves_tape(tape):
  {==}

def Laws.serial_exhaustion_preserves_tape(tape):
  {==}

def Laws.inner_rollback_restores_outer_and_entry_position():
  {==}

def Laws.inner_commit_restores_outer_and_keeps_current_position():
  {==}

def Laws.outer_rollback_closes_tape_and_restores_entry():
  {==}

def Laws.outer_commit_closes_tape_and_keeps_current():
  {==}

def Laws.outer_cannot_end_before_inner():
  {==}

def Laws.stale_inner_mark_cannot_end_outer():
  {==}

def Laws.foreign_mark_preserves_active_tape(tape, mode):
  {==}

def Laws.direct_rewind_succeeds_without_checked_scope():
  {==}

def Laws.direct_rewind_is_rejected_during_outer_scope():
  {==}

def Laws.direct_rewind_is_rejected_during_inner_scope():
  {==}

def Laws.successful_begin_increments_depth_and_scope_count(depth, high, blocked, scopes, rollbacks, commits, invalid):
  {==}

def Laws.new_depth_peak_is_monotonic(depth, high, blocked, scopes, rollbacks, commits, invalid):
  {==}

def Laws.blocked_begin_changes_only_blocked_metric(depth, high, blocked, scopes, rollbacks, commits, invalid):
  {==}

def Laws.rollback_decrements_depth_and_increments_rollbacks(remaining, high, blocked, scopes, rollbacks, commits, invalid):
  {==}

def Laws.commit_decrements_depth_and_increments_commits(remaining, high, blocked, scopes, rollbacks, commits, invalid):
  {==}

def Laws.invalid_end_changes_only_invalid_metric(depth, high, blocked, scopes, rollbacks, commits, invalid):
  {==}
