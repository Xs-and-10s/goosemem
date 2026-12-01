import Base

type Authority is Data:
  Owner{}
  Child{}
  Foreign{}

def delegate(+authority: Authority) -> Authority:
  match authority:
    case Owner{}: Child{}
    case Child{}: Child{}
    case Foreign{}: Foreign{}

type BudgetState is Data:
  Usable{}
  ForeignBudget{}
  Expired{}

type Room is Data:
  Enough{}
  Full{}

type Count is Data:
  ZeroBytes{}
  PositiveBytes{}
  InvalidBytes{}

type Payload is Data:
  Empty{}
  Present{}

type Metrics is Data:
  Counts{
    used: Nat,
    high: Nat,
    blocked: Nat,
    allocations: Nat,
    invalid: Nat,
    payload: Payload,
  }

type Allocation is Data:
  Accepted{metrics: Metrics}
  CapacityBlocked{metrics: Metrics}
  Rejected{metrics: Metrics}

def note_invalid(+metrics: Metrics) -> Metrics:
  match metrics:
    case Counts{used, high, blocked, allocations, invalid, payload}:
      Counts{used, high, blocked, allocations, 1n+invalid, payload}

def note_blocked(+metrics: Metrics) -> Metrics:
  match metrics:
    case Counts{used, high, blocked, allocations, invalid, payload}:
      Counts{used, high, 1n+blocked, allocations, invalid, payload}

def note_growth(+metrics: Metrics, +new_peak: Bool) -> Metrics:
  match metrics:
    case Counts{used, high, blocked, allocations, invalid, payload}:
      match new_peak:
        case True{}:
          Counts{1n+used, 1n+high, blocked, 1n+allocations, invalid, Present{}}
        case False{}:
          Counts{1n+used, high, blocked, 1n+allocations, invalid, Present{}}

def allocate_usable(+room: Room, +count: Count, +metrics: Metrics, +new_peak: Bool) -> Allocation:
  match room count:
    case _ InvalidBytes{}: Rejected{note_invalid(metrics)}
    case _ ZeroBytes{}: Accepted{metrics}
    case Enough{} PositiveBytes{}: Accepted{note_growth(metrics, new_peak)}
    case Full{} PositiveBytes{}: CapacityBlocked{note_blocked(metrics)}

def allocate(+budget: BudgetState, +room: Room, +count: Count, +metrics: Metrics, +new_peak: Bool) -> Allocation:
  match budget:
    case Usable{}: allocate_usable(room, count, metrics, new_peak)
    case ForeignBudget{}: Rejected{note_invalid(metrics)}
    case Expired{}: Rejected{note_invalid(metrics)}

type SpanState is Data:
  InBounds{}
  Outside{}

def viewable(+span: SpanState) -> Bool:
  match span:
    case InBounds{}: True{}
    case Outside{}: False{}
