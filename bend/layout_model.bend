# Pure policy model for offset-aligned, zeroed byte reservations. Alignment is
# relative to arena byte zero; absolute address alignment is outside Goose's
# current language contract.

import Base

type Alignment is Data:
  ValidAlignment{}
  InvalidAlignment{}

type Size is Data:
  ZeroSize{}
  PositiveSize{amount: Nat}
  InvalidSize{}

type Offset is Data:
  AlreadyAligned{}
  NeedsPadding{amount: Nat}

type Room is Data:
  Enough{}
  LacksPadding{}
  LacksPayload{}

type Contents is Data:
  Previous{}
  Zeroed{}

type Metrics is Data:
  Counts{
    used: Nat,
    padding: Nat,
    blocked: Nat,
    reservations: Nat,
    invalid: Nat,
    contents: Contents,
  }

type Start is Data:
  AlignedStart{}

type ReservationResult is Data:
  Accepted{start: Start, metrics: Metrics}
  Blocked{metrics: Metrics}
  Rejected{metrics: Metrics}

def note_invalid(+metrics: Metrics) -> Metrics:
  match metrics:
    case Counts{used, padding, blocked, reservations, invalid, contents}:
      Counts{used, padding, blocked, reservations, 1n+invalid, contents}

def note_blocked(+metrics: Metrics) -> Metrics:
  match metrics:
    case Counts{used, padding, blocked, reservations, invalid, contents}:
      Counts{used, padding, 1n+blocked, reservations, invalid, contents}

def accept_aligned_positive(+amount: Nat, +metrics: Metrics) -> ReservationResult:
  match metrics:
    case Counts{used, padding, blocked, reservations, invalid, _}:
      Accepted{AlignedStart{}, Counts{(amount + used : Nat), padding, blocked, 1n+reservations, invalid, Zeroed{}}}

def accept_aligned(+size: Size, +metrics: Metrics) -> ReservationResult:
  match size:
    case ZeroSize{}: Accepted{AlignedStart{}, metrics}
    case PositiveSize{amount}: accept_aligned_positive(amount, metrics)
    case InvalidSize{}: Rejected{note_invalid(metrics)}

def accept_padded(+size: Size, +pad: Nat, +metrics: Metrics) -> ReservationResult:
  match size metrics:
    case ZeroSize{} Counts{used, padding, blocked, reservations, invalid, _}:
      Accepted{AlignedStart{}, Counts{(pad + used : Nat), (pad + padding : Nat), blocked, 1n+reservations, invalid, Zeroed{}}}
    case PositiveSize{amount} Counts{used, padding, blocked, reservations, invalid, _}:
      Accepted{AlignedStart{}, Counts{(amount + pad + used : Nat), (pad + padding : Nat), blocked, 1n+reservations, invalid, Zeroed{}}}
    case InvalidSize{} metrics:
      Rejected{note_invalid(metrics)}

def reserve_with_room(+room: Room, +offset: Offset, +size: Size, +metrics: Metrics) -> ReservationResult:
  match room offset:
    case LacksPadding{} _: Blocked{note_blocked(metrics)}
    case LacksPayload{} _: Blocked{note_blocked(metrics)}
    case Enough{} AlreadyAligned{}: accept_aligned(size, metrics)
    case Enough{} NeedsPadding{pad}: accept_padded(size, pad, metrics)

def reserve(
  +alignment: Alignment,
  size: Size,
  offset: Offset,
  room: Room,
  +metrics: Metrics,
) -> ReservationResult:
  match alignment size:
    case InvalidAlignment{} _: Rejected{note_invalid(metrics)}
    case ValidAlignment{} InvalidSize{}: Rejected{note_invalid(metrics)}
    case ValidAlignment{} ZeroSize{}:
      reserve_with_room(room, offset, ZeroSize{}, metrics)
    case ValidAlignment{} PositiveSize{amount}:
      reserve_with_room(room, offset, PositiveSize{amount}, metrics)
