// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// A reference to one entry of an [`Arena`].
///
/// A handle carries nothing but a position, so it says nothing about which
/// arena issued it. Every use that hands a handle to an arena of another kind
/// is a compiler bug rather than a diagnostic, and is reported as one.
#derive(Eq, Hash, Compare, Debug)
pub(all) struct Handle {
  index : Int32
}

///|
pub fn Handle::new(index : Int32) -> Handle {
  { index, }
}

///|
pub fn Handle::to_int(self : Handle) -> Int32 {
  self.index
}

///|
/// A dense, append-only store backed by `@seq.Arena`, which keeps types,
/// constants, globals, functions, expressions and statements addressable.
pub struct Arena[T] {
  priv inner : @seq.Arena[T]
}

///|
pub fn[T] Arena::new() -> Arena[T] {
  { inner: @seq.Arena::new(), }
}

///|
pub fn[T] Arena::add(self : Arena[T], value : T) -> Handle {
  { index: self.inner.alloc(value).index, }
}

///|
pub fn[T] Arena::len(self : Arena[T]) -> Int32 {
  self.inner.length()
}

///|
pub fn[T] Arena::is_empty(self : Arena[T]) -> Bool {
  self.inner.is_empty()
}

///|
fn[T] Arena::check(self : Arena[T], handle : Handle) -> Unit {
  let index = handle.index
  if index < 0 || index >= self.inner.length() {
    abort(
      "handle \{index} is outside an arena of \{self.inner.length()} entries",
    )
  }
}

///|
pub fn[T] Arena::get(self : Arena[T], handle : Handle) -> T {
  self.check(handle)
  self.inner.at({ index: handle.index, })
}

///|
pub fn[T] Arena::set(self : Arena[T], handle : Handle, value : T) -> Unit {
  self.check(handle)
  ignore(self.inner.set({ index: handle.index, }, value))
}

///|
pub fn[T] Arena::get_or(self : Arena[T], handle : Handle, fallback : T) -> T {
  let index = handle.index
  if index < 0 || index >= self.inner.length() {
    fallback
  } else {
    self.inner.at({ index, })
  }
}

///|
/// The index of the first entry for which `pred` holds.
pub fn[T] Arena::find(self : Arena[T], pred : (T) -> Bool) -> Handle? {
  for index in 0..<self.inner.length() {
    if pred(self.inner.at({ index, })) {
      return Some({ index, })
    }
  }
  None
}

///|
pub fn[T] Arena::iter(self : Arena[T]) -> Iter[T] {
  self.inner.iter()
}

///|
/// Walks the arena in index order, handing out the handle and the entry.
pub fn[T] Arena::each(self : Arena[T], visit : (Handle, T) -> Unit) -> Unit {
  for index in 0..<self.inner.length() {
    visit({ index, }, self.inner.at({ index, }))
  }
}

///|
/// Rebuilds the arena from the entries `keep` selects, remapping handles.
pub fn[T] Arena::compact(
  self : Arena[T],
  keep : (Handle, T) -> Bool,
) -> (Arena[T], Array[Int32]) {
  let kept = Arena::new()
  let remap = []
  for index in 0..<self.inner.length() {
    let handle = { index, }
    let val = self.inner.at({ index, })
    if keep(handle, val) {
      remap.push(kept.add(val).index)
    } else {
      remap.push(-1)
    }
  }
  (kept, remap)
}

///|
pub impl[T : Debug] Debug for Arena[T] with fn to_repr(self) {
  Repr::opaque_("Arena", Repr::array(self.inner.to_array().map(x => Repr(x))))
}
