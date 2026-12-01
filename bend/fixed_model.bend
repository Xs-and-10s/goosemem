# Model the properties that distinguish a caller-backed arena from ByteArena:
# allocation changes a logical cursor while the physical backing identity and
# length remain fixed, and rewind invalidates a suffix logically without
# deallocating its bytes.

import Base
import ./arena_model.bend as Arena

type Backing is Data:
  Bytes{identity: Nat, length: Nat}

type FixedState is Data:
  State{backing: Backing, metrics: Arena.Metrics}

type FixedAllocation is Data:
  Accepted{state: FixedState}
  CapacityBlocked{state: FixedState}
  Rejected{state: FixedState}

def wrap_allocation(+backing: Backing, +allocation: Arena.Allocation) -> FixedAllocation:
  match allocation:
    case Arena.Accepted{next}: Accepted{State{backing, next}}
    case Arena.CapacityBlocked{next}: CapacityBlocked{State{backing, next}}
    case Arena.Rejected{next}: Rejected{State{backing, next}}

def allocate(
  +budget: Arena.BudgetState,
  +room: Arena.Room,
  +count: Arena.Count,
  +state: FixedState,
  +new_peak: Bool,
) -> FixedAllocation:
  match state:
    case State{backing, metrics}:
      wrap_allocation(backing, Arena.allocate(budget, room, count, metrics, new_peak))

type Region is Data:
  RetainedPrefix{}
  RewoundSuffix{}

def logically_viewable_after_rewind(+region: Region) -> Bool:
  match region:
    case RetainedPrefix{}: True{}
    case RewoundSuffix{}: False{}

type Contents is Data:
  Present{}

# Rewind moves only the logical cursor. Bytes in the physical suffix remain
# present until a later successful allocation overwrites them.
def physical_suffix_after_rewind(+contents: Contents) -> Contents:
  contents

def backing_of(+state: FixedState) -> Backing:
  match state:
    case State{backing, _}: backing

def backing_after(+allocation: FixedAllocation) -> Backing:
  match allocation:
    case Accepted{state}: backing_of(state)
    case CapacityBlocked{state}: backing_of(state)
    case Rejected{state}: backing_of(state)
