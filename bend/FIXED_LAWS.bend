# Contract specific to caller-supplied fixed backing.

import Base
import ./arena_model.bend as Arena
import ./fixed_model.bend as Fixed

law successful_growth_preserves_physical_backing:
  for +identity: Nat
  for +length: Nat
  for +metrics: Arena.Metrics
  for +peak: Bool
  {Fixed.backing_after(Fixed.allocate(
      Arena.Usable{}, Arena.Enough{}, Arena.PositiveBytes{},
      Fixed.State{Fixed.Bytes{identity, length}, metrics}, peak
    )) == Fixed.Bytes{identity, length} : Fixed.Backing}

law capacity_failure_preserves_physical_backing:
  for +identity: Nat
  for +length: Nat
  for +metrics: Arena.Metrics
  for +peak: Bool
  {Fixed.backing_after(Fixed.allocate(
      Arena.Usable{}, Arena.Full{}, Arena.PositiveBytes{},
      Fixed.State{Fixed.Bytes{identity, length}, metrics}, peak
    )) == Fixed.Bytes{identity, length} : Fixed.Backing}

law foreign_budget_preserves_physical_backing:
  for +identity: Nat
  for +length: Nat
  for +metrics: Arena.Metrics
  for +room: Arena.Room
  for +count: Arena.Count
  for +peak: Bool
  {Fixed.backing_after(Fixed.allocate(
      Arena.ForeignBudget{}, room, count,
      Fixed.State{Fixed.Bytes{identity, length}, metrics}, peak
    )) == Fixed.Bytes{identity, length} : Fixed.Backing}

law invalid_count_with_room_preserves_physical_backing:
  for +identity: Nat
  for +length: Nat
  for +metrics: Arena.Metrics
  for +peak: Bool
  {Fixed.backing_after(Fixed.allocate(
      Arena.Usable{}, Arena.Enough{}, Arena.InvalidBytes{},
      Fixed.State{Fixed.Bytes{identity, length}, metrics}, peak
    )) == Fixed.Bytes{identity, length} : Fixed.Backing}

law invalid_count_at_limit_preserves_physical_backing:
  for +identity: Nat
  for +length: Nat
  for +metrics: Arena.Metrics
  for +peak: Bool
  {Fixed.backing_after(Fixed.allocate(
      Arena.Usable{}, Arena.Full{}, Arena.InvalidBytes{},
      Fixed.State{Fixed.Bytes{identity, length}, metrics}, peak
    )) == Fixed.Bytes{identity, length} : Fixed.Backing}

law zero_growth_with_room_preserves_physical_backing:
  for +identity: Nat
  for +length: Nat
  for +metrics: Arena.Metrics
  for +peak: Bool
  {Fixed.backing_after(Fixed.allocate(
      Arena.Usable{}, Arena.Enough{}, Arena.ZeroBytes{},
      Fixed.State{Fixed.Bytes{identity, length}, metrics}, peak
    )) == Fixed.Bytes{identity, length} : Fixed.Backing}

law zero_growth_at_limit_preserves_physical_backing:
  for +identity: Nat
  for +length: Nat
  for +metrics: Arena.Metrics
  for +peak: Bool
  {Fixed.backing_after(Fixed.allocate(
      Arena.Usable{}, Arena.Full{}, Arena.ZeroBytes{},
      Fixed.State{Fixed.Bytes{identity, length}, metrics}, peak
    )) == Fixed.Bytes{identity, length} : Fixed.Backing}

law retained_prefix_remains_logically_viewable_after_rewind:
  {Fixed.logically_viewable_after_rewind(Fixed.RetainedPrefix{}) == True{} : Bool}

law rewound_suffix_is_not_logically_viewable_after_rewind:
  {Fixed.logically_viewable_after_rewind(Fixed.RewoundSuffix{}) == False{} : Bool}

law rewind_does_not_physically_erase_suffix:
  {Fixed.physical_suffix_after_rewind(Fixed.Present{}) == Fixed.Present{} : Fixed.Contents}
