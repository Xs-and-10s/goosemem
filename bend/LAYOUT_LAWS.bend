import Base
import ./layout_model.bend as Layout

law invalid_alignment_is_atomic_and_counted:
  for +used: Nat
  for +padding: Nat
  for +blocked: Nat
  for +reservations: Nat
  for +invalid: Nat
  for +contents: Layout.Contents
  for +size: Layout.Size
  for +offset: Layout.Offset
  for +room: Layout.Room
  {Layout.reserve(
      Layout.InvalidAlignment{}, size, offset, room,
      Layout.Counts{used, padding, blocked, reservations, invalid, contents}
    ) == Layout.Rejected{
      Layout.Counts{used, padding, blocked, reservations, 1n+invalid, contents}
    } : Layout.ReservationResult}

law invalid_size_is_atomic_and_counted:
  for +used: Nat
  for +padding: Nat
  for +blocked: Nat
  for +reservations: Nat
  for +invalid: Nat
  for +contents: Layout.Contents
  for +offset: Layout.Offset
  {Layout.reserve(
      Layout.ValidAlignment{}, Layout.InvalidSize{}, offset, Layout.Enough{},
      Layout.Counts{used, padding, blocked, reservations, invalid, contents}
    ) == Layout.Rejected{
      Layout.Counts{used, padding, blocked, reservations, 1n+invalid, contents}
    } : Layout.ReservationResult}

law insufficient_padding_room_for_zero_is_atomic_backpressure:
  for +used: Nat
  for +padding: Nat
  for +blocked: Nat
  for +reservations: Nat
  for +invalid: Nat
  for +contents: Layout.Contents
  for +offset: Layout.Offset
  {Layout.reserve(
      Layout.ValidAlignment{}, Layout.ZeroSize{}, offset, Layout.LacksPadding{},
      Layout.Counts{used, padding, blocked, reservations, invalid, contents}
    ) == Layout.Blocked{
      Layout.Counts{used, padding, 1n+blocked, reservations, invalid, contents}
    } : Layout.ReservationResult}

law insufficient_padding_room_for_payload_is_atomic_backpressure:
  for +used: Nat
  for +padding: Nat
  for +blocked: Nat
  for +reservations: Nat
  for +invalid: Nat
  for +contents: Layout.Contents
  for +amount: Nat
  for +offset: Layout.Offset
  {Layout.reserve(
      Layout.ValidAlignment{}, Layout.PositiveSize{amount}, offset, Layout.LacksPadding{},
      Layout.Counts{used, padding, blocked, reservations, invalid, contents}
    ) == Layout.Blocked{
      Layout.Counts{used, padding, 1n+blocked, reservations, invalid, contents}
    } : Layout.ReservationResult}

law insufficient_payload_room_for_zero_is_atomic_backpressure:
  for +used: Nat
  for +padding: Nat
  for +blocked: Nat
  for +reservations: Nat
  for +invalid: Nat
  for +contents: Layout.Contents
  for +offset: Layout.Offset
  {Layout.reserve(
      Layout.ValidAlignment{}, Layout.ZeroSize{}, offset, Layout.LacksPayload{},
      Layout.Counts{used, padding, blocked, reservations, invalid, contents}
    ) == Layout.Blocked{
      Layout.Counts{used, padding, 1n+blocked, reservations, invalid, contents}
    } : Layout.ReservationResult}

law insufficient_payload_room_for_payload_is_atomic_backpressure:
  for +used: Nat
  for +padding: Nat
  for +blocked: Nat
  for +reservations: Nat
  for +invalid: Nat
  for +contents: Layout.Contents
  for +amount: Nat
  for +offset: Layout.Offset
  {Layout.reserve(
      Layout.ValidAlignment{}, Layout.PositiveSize{amount}, offset, Layout.LacksPayload{},
      Layout.Counts{used, padding, blocked, reservations, invalid, contents}
    ) == Layout.Blocked{
      Layout.Counts{used, padding, 1n+blocked, reservations, invalid, contents}
    } : Layout.ReservationResult}

law aligned_zero_size_is_a_noop:
  for +metrics: Layout.Metrics
  {Layout.reserve(
      Layout.ValidAlignment{}, Layout.ZeroSize{}, Layout.AlreadyAligned{},
      Layout.Enough{}, metrics
    ) == Layout.Accepted{Layout.AlignedStart{}, metrics} : Layout.ReservationResult}

law unaligned_zero_size_consumes_only_padding:
  for +pad: Nat
  for +used: Nat
  for +padding: Nat
  for +blocked: Nat
  for +reservations: Nat
  for +invalid: Nat
  for +contents: Layout.Contents
  {Layout.reserve(
      Layout.ValidAlignment{}, Layout.ZeroSize{}, Layout.NeedsPadding{pad},
      Layout.Enough{},
      Layout.Counts{used, padding, blocked, reservations, invalid, contents}
    ) == Layout.Accepted{
      Layout.AlignedStart{},
      Layout.Counts{(pad + used : Nat), (pad + padding : Nat), blocked, 1n+reservations, invalid, Layout.Zeroed{}}
    } : Layout.ReservationResult}

law aligned_positive_size_consumes_payload_only:
  for +amount: Nat
  for +used: Nat
  for +padding: Nat
  for +blocked: Nat
  for +reservations: Nat
  for +invalid: Nat
  for +contents: Layout.Contents
  {Layout.reserve(
      Layout.ValidAlignment{}, Layout.PositiveSize{amount}, Layout.AlreadyAligned{},
      Layout.Enough{},
      Layout.Counts{used, padding, blocked, reservations, invalid, contents}
    ) == Layout.Accepted{
      Layout.AlignedStart{},
      Layout.Counts{(amount + used : Nat), padding, blocked, 1n+reservations, invalid, Layout.Zeroed{}}
    } : Layout.ReservationResult}

law padded_positive_size_charges_padding_and_payload:
  for +amount: Nat
  for +pad: Nat
  for +used: Nat
  for +padding: Nat
  for +blocked: Nat
  for +reservations: Nat
  for +invalid: Nat
  for +contents: Layout.Contents
  {Layout.reserve(
      Layout.ValidAlignment{}, Layout.PositiveSize{amount}, Layout.NeedsPadding{pad},
      Layout.Enough{},
      Layout.Counts{used, padding, blocked, reservations, invalid, contents}
    ) == Layout.Accepted{
      Layout.AlignedStart{},
      Layout.Counts{(amount + pad + used : Nat), (pad + padding : Nat), blocked, 1n+reservations, invalid, Layout.Zeroed{}}
    } : Layout.ReservationResult}

law success_never_increments_blocked_or_invalid:
  for +amount: Nat
  for +pad: Nat
  for +used: Nat
  for +padding: Nat
  for +blocked: Nat
  for +reservations: Nat
  for +invalid: Nat
  {Layout.reserve(
      Layout.ValidAlignment{}, Layout.PositiveSize{amount}, Layout.NeedsPadding{pad},
      Layout.Enough{},
      Layout.Counts{used, padding, blocked, reservations, invalid, Layout.Previous{}}
    ) == Layout.Accepted{
      Layout.AlignedStart{},
      Layout.Counts{(amount + pad + used : Nat), (pad + padding : Nat), blocked, 1n+reservations, invalid, Layout.Zeroed{}}
    } : Layout.ReservationResult}
