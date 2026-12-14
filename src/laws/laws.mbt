// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Align a non-negative byte offset up to a 4-byte SPIR-V word boundary.
pub fn align_to_4(
  size : Int32,
) -> Int32 where {
  proof_require: size >= 0 && size <= 1073741820,
  proof_ensure: r => r >= size && r < size + 4 && r % 4 == 0,
} {
  let rem = size % 4
  if rem == 0 {
    size
  } else {
    size + (4 - rem)
  }
}

///|
/// Align a non-negative byte offset up to a 16-byte uniform buffer boundary.
pub fn align_to_16(
  size : Int32,
) -> Int32 where {
  proof_require: size >= 0 && size <= 1073741808,
  proof_ensure: r => r >= size && r < size + 16 && r % 16 == 0,
} {
  let rem = size % 16
  if rem == 0 {
    size
  } else {
    size + (16 - rem)
  }
}

///|
/// Check whether an arena handle index lies strictly within `[0, arena_len)`.
pub fn handle_in_bounds(
  idx : Int32,
  arena_len : Int32,
) -> Bool where {
  proof_require: arena_len >= 0,
  proof_ensure: ok => !ok || (idx >= 0 && idx < arena_len),
} {
  idx >= 0 && idx < arena_len
}
