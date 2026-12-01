import Base

type Entry is Data:
  NeverUsed{}
  Vacant{serial: Nat}
  Live{serial: Nat}

type Handle is Data:
  Invalid{}
  Token{serial: Nat}

def resolve(+entry: Entry, +handle: Handle) -> Bool:
  match entry handle:
    case Live{actual} Token{wanted}: Nat.is_eq(actual, wanted)
    case _ _: False{}

type Capacity is Data:
  Room{}
  Full{}

type SerialRoom is Data:
  MayAdvance{}
  Exhausted{}

type Refusal is Data:
  AtCapacity{}
  SerialExhausted{}
  Occupied{}

type InsertResult is Data:
  Inserted{entry: Entry, handle: Handle}
  Refused{entry: Entry, reason: Refusal}

def insert(+capacity: Capacity, +serial_room: SerialRoom, +entry: Entry) -> InsertResult:
  match capacity serial_room entry:
    case Room{} _ NeverUsed{}: Inserted{Live{1n}, Token{1n}}
    case Full{} _ NeverUsed{}: Refused{NeverUsed{}, AtCapacity{}}
    case _ MayAdvance{} Vacant{serial}: Inserted{Live{1n+serial}, Token{1n+serial}}
    case _ Exhausted{} Vacant{serial}: Refused{Vacant{serial}, SerialExhausted{}}
    case _ _ Live{serial}: Refused{Live{serial}, Occupied{}}

type RemoveResult is Data:
  Removed{entry: Entry}
  Unchanged{entry: Entry}

def remove_live(+actual: Nat, +matches: Bool) -> RemoveResult:
  match matches:
    case True{}: Removed{Vacant{actual}}
    case False{}: Unchanged{Live{actual}}

def remove(+entry: Entry, +handle: Handle) -> RemoveResult:
  match entry handle:
    case Live{actual} Token{wanted}: remove_live(actual, Nat.is_eq(actual, wanted))
    case NeverUsed{} _: Unchanged{NeverUsed{}}
    case Vacant{serial} _: Unchanged{Vacant{serial}}
    case Live{serial} Invalid{}: Unchanged{Live{serial}}

type Metrics is Data:
  Counts{
    live: Nat,
    high: Nat,
    blocked: Nat,
    allocations: Nat,
    releases: Nat,
    stale: Nat,
  }

def note_insert(+metrics: Metrics, +new_peak: Bool) -> Metrics:
  match metrics:
    case Counts{live, high, blocked, allocations, releases, stale}:
      match new_peak:
        case True{}: Counts{1n+live, 1n+high, blocked, 1n+allocations, releases, stale}
        case False{}: Counts{1n+live, high, blocked, 1n+allocations, releases, stale}

def note_blocked(+metrics: Metrics) -> Metrics:
  match metrics:
    case Counts{live, high, blocked, allocations, releases, stale}:
      Counts{live, high, 1n+blocked, allocations, releases, stale}

def note_release(+metrics: Metrics) -> Metrics:
  match metrics:
    case Counts{0n, high, blocked, allocations, releases, stale}:
      Counts{0n, high, blocked, allocations, releases, stale}
    case Counts{1n+remaining, high, blocked, allocations, releases, stale}:
      Counts{remaining, high, blocked, allocations, 1n+releases, stale}

def note_stale(+metrics: Metrics) -> Metrics:
  match metrics:
    case Counts{live, high, blocked, allocations, releases, stale}:
      Counts{live, high, blocked, allocations, releases, 1n+stale}
