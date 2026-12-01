import Base

type Tape is Data:
  NoScope{}
  OuterTop{}
  InnerTop{}

type Mark is Data:
  OuterToken{}
  InnerToken{}
  StaleToken{}
  ForeignToken{}

type Position is Data:
  ScratchEntry{}
  ScratchCurrent{}

type EndMode is Data:
  RollBack{}
  Keep{}

type BeginRoom is Data:
  DepthRoom{}
  DepthFull{}
  SerialFull{}

type BeginResult is Data:
  Began{tape: Tape}
  BeginBlocked{tape: Tape}

def begin(+room: BeginRoom, +tape: Tape) -> BeginResult:
  match room:
    case DepthFull{}: BeginBlocked{tape}
    case SerialFull{}: BeginBlocked{tape}
    case DepthRoom{}:
      match tape:
        case NoScope{}: Began{OuterTop{}}
        case OuterTop{}: Began{InnerTop{}}
        case InnerTop{}: BeginBlocked{InnerTop{}}

type EndResult is Data:
  Ended{tape: Tape, position: Position}
  EndInvalid{tape: Tape, position: Position}

def finish_valid(+next: Tape, +mode: EndMode) -> EndResult:
  match mode:
    case RollBack{}: Ended{next, ScratchEntry{}}
    case Keep{}: Ended{next, ScratchCurrent{}}

def finish_outer(+tape: Tape, +mode: EndMode) -> EndResult:
  match tape:
    case OuterTop{}: finish_valid(NoScope{}, mode)
    case _: EndInvalid{tape, ScratchCurrent{}}

def finish_inner(+tape: Tape, +mode: EndMode) -> EndResult:
  match tape:
    case InnerTop{}: finish_valid(OuterTop{}, mode)
    case _: EndInvalid{tape, ScratchCurrent{}}

def finish(+tape: Tape, +mark: Mark, +mode: EndMode) -> EndResult:
  match mark:
    case OuterToken{}: finish_outer(tape, mode)
    case InnerToken{}: finish_inner(tape, mode)
    case StaleToken{}: EndInvalid{tape, ScratchCurrent{}}
    case ForeignToken{}: EndInvalid{tape, ScratchCurrent{}}

type DirectResult is Data:
  DirectRewound{position: Position}
  DirectRejected{position: Position}

def direct_rewind(+tape: Tape) -> DirectResult:
  match tape:
    case NoScope{}: DirectRewound{ScratchEntry{}}
    case _: DirectRejected{ScratchCurrent{}}

type Metrics is Data:
  Counts{
    depth: Nat,
    high: Nat,
    blocked: Nat,
    scopes: Nat,
    rollbacks: Nat,
    commits: Nat,
    invalid: Nat,
  }

def note_begin(+metrics: Metrics, +new_peak: Bool) -> Metrics:
  match metrics:
    case Counts{depth, high, blocked, scopes, rollbacks, commits, invalid}:
      match new_peak:
        case True{}:
          Counts{1n+depth, 1n+high, blocked, 1n+scopes, rollbacks, commits, invalid}
        case False{}:
          Counts{1n+depth, high, blocked, 1n+scopes, rollbacks, commits, invalid}

def note_blocked(+metrics: Metrics) -> Metrics:
  match metrics:
    case Counts{depth, high, blocked, scopes, rollbacks, commits, invalid}:
      Counts{depth, high, 1n+blocked, scopes, rollbacks, commits, invalid}

def note_rollback(+metrics: Metrics) -> Metrics:
  match metrics:
    case Counts{0n, high, blocked, scopes, rollbacks, commits, invalid}:
      Counts{0n, high, blocked, scopes, rollbacks, commits, invalid}
    case Counts{1n+remaining, high, blocked, scopes, rollbacks, commits, invalid}:
      Counts{remaining, high, blocked, scopes, 1n+rollbacks, commits, invalid}

def note_commit(+metrics: Metrics) -> Metrics:
  match metrics:
    case Counts{0n, high, blocked, scopes, rollbacks, commits, invalid}:
      Counts{0n, high, blocked, scopes, rollbacks, commits, invalid}
    case Counts{1n+remaining, high, blocked, scopes, rollbacks, commits, invalid}:
      Counts{remaining, high, blocked, scopes, rollbacks, 1n+commits, invalid}

def note_invalid(+metrics: Metrics) -> Metrics:
  match metrics:
    case Counts{depth, high, blocked, scopes, rollbacks, commits, invalid}:
      Counts{depth, high, blocked, scopes, rollbacks, commits, 1n+invalid}
