import ./LAYOUT_LAWS.bend as Laws

def Laws.invalid_alignment_is_atomic_and_counted(used, padding, blocked, reservations, invalid, contents, size, offset, room):
  {==}

def Laws.invalid_size_is_atomic_and_counted(used, padding, blocked, reservations, invalid, contents, offset):
  {==}

def Laws.insufficient_padding_room_for_zero_is_atomic_backpressure(used, padding, blocked, reservations, invalid, contents, offset):
  {==}

def Laws.insufficient_padding_room_for_payload_is_atomic_backpressure(used, padding, blocked, reservations, invalid, contents, amount, offset):
  {==}

def Laws.insufficient_payload_room_for_zero_is_atomic_backpressure(used, padding, blocked, reservations, invalid, contents, offset):
  {==}

def Laws.insufficient_payload_room_for_payload_is_atomic_backpressure(used, padding, blocked, reservations, invalid, contents, amount, offset):
  {==}

def Laws.aligned_zero_size_is_a_noop(metrics):
  {==}

def Laws.unaligned_zero_size_consumes_only_padding(pad, used, padding, blocked, reservations, invalid, contents):
  {==}

def Laws.aligned_positive_size_consumes_payload_only(amount, used, padding, blocked, reservations, invalid, contents):
  {==}

def Laws.padded_positive_size_charges_padding_and_payload(amount, pad, used, padding, blocked, reservations, invalid, contents):
  {==}

def Laws.success_never_increments_blocked_or_invalid(amount, pad, used, padding, blocked, reservations, invalid):
  {==}
