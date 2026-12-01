import ./ARENA_LAWS.bend as Laws

def Laws.owner_delegates_only_child_authority():
  {==}

def Laws.child_cannot_regrant_owner_authority():
  {==}

def Laws.foreign_authority_stays_foreign():
  {==}

def Laws.zero_byte_allocation_with_room_is_successful_noop(metrics, peak):
  {==}

def Laws.zero_byte_allocation_at_limit_is_successful_noop(metrics, peak):
  {==}

def Laws.growth_with_room_updates_use_and_allocation(used, high, blocked, allocations, invalid, payload):
  {==}

def Laws.growth_to_new_peak_updates_high_water(used, high, blocked, allocations, invalid, payload):
  {==}

def Laws.capacity_failure_preserves_use_allocation_and_payload(used, high, blocked, allocations, invalid, payload, peak):
  {==}

def Laws.foreign_budget_preserves_store_and_counts_invalid(used, high, blocked, allocations, invalid, payload, room, count, peak):
  {==}

def Laws.expired_budget_preserves_store_and_counts_invalid(used, high, blocked, allocations, invalid, payload, room, count, peak):
  {==}

def Laws.negative_count_with_room_preserves_store_and_counts_invalid(used, high, blocked, allocations, invalid, payload, peak):
  {==}

def Laws.negative_count_at_limit_preserves_store_and_counts_invalid(used, high, blocked, allocations, invalid, payload, peak):
  {==}

def Laws.valid_span_is_viewable():
  {==}

def Laws.invalid_span_is_not_viewable():
  {==}
