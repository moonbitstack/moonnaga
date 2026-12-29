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

///|
/// Branchless `Restrict` bounds clamp guarantees the result lies in `[0, len)`.
pub fn clamp_index_in_bounds(
  idx : Int32,
  len : Int32,
) -> Int32 where {
  proof_require: len > 0,
  proof_ensure: r => r >= 0 && r < len,
} {
  if idx < 0 {
    0
  } else if idx >= len {
    len - 1
  } else {
    idx
  }
}

///|
/// `clamp_index_in_bounds` is the identity on already-valid indices.
pub fn clamp_index_idempotent(
  idx : Int32,
  len : Int32,
) -> Int32 where {
  proof_require: len > 0 && idx >= 0 && idx < len,
  proof_ensure: r => r == idx,
} {
  if idx < 0 {
    0
  } else if idx >= len {
    len - 1
  } else {
    idx
  }
}

///|
/// `align_to_4` is idempotent on already 4-byte-aligned offsets.
pub fn align_to_4_idempotent(
  size : Int32,
) -> Int32 where {
  proof_require: size >= 0 && size <= 1073741820 && size % 4 == 0,
  proof_ensure: r => r == size,
} {
  let rem = size % 4
  if rem == 0 {
    size
  } else {
    size + (4 - rem)
  }
}

///|
/// `align_to_16` is idempotent on already 16-byte-aligned offsets.
pub fn align_to_16_idempotent(
  size : Int32,
) -> Int32 where {
  proof_require: size >= 0 && size <= 1073741808 && size % 16 == 0,
  proof_ensure: r => r == size,
} {
  let rem = size % 16
  if rem == 0 {
    size
  } else {
    size + (16 - rem)
  }
}

///|
/// `vec3` WGSL uniform alignment equals `4 * width` (same as `vec4`).
pub fn vec3_align_is_vec4(
  width : Int32,
) -> Int32 where {
  proof_require: width == 2 || width == 4,
  proof_ensure: r => r == 4 * width && r >= 3 * width,
} {
  4 * width
}

///|
/// SPIR-V string encoding word count for `byte_len` UTF-8 bytes (includes NUL).
pub fn spirv_string_words(
  byte_len : Int32,
) -> Int32 where {
  proof_require: byte_len >= 0 && byte_len <= 1000000,
  proof_ensure: w => {
    w >= 1 && w * 4 >= byte_len + 1 && (w - 1) * 4 < byte_len + 1
  },
} {
  (byte_len + 4) / 4
}

///|
/// Linear slot index for `(group, binding)` with `stride` bindings per group.
pub fn binding_slot_injective(
  group : Int32,
  binding : Int32,
  stride : Int32,
) -> Int32 where {
  proof_require: group >= 0 &&
  group < 16 &&
  binding >= 0 &&
  binding < stride &&
  stride > 0 &&
  stride <= 1024,
  proof_ensure: s => s >= 0 && s / stride == group && s % stride == binding,
} {
  group * stride + binding
}

///|
/// Compact remap preserves monotonicity when kept count strictly advances.
pub fn compact_remap_valid(
  kept_so_far : Int32,
  total_len : Int32,
) -> Int32 where {
  proof_require: kept_so_far >= 0 && kept_so_far < total_len,
  proof_ensure: r => r >= 0 && r < total_len && r == kept_so_far,
} {
  kept_so_far
}

///|
/// `std140` struct span is always >= member end offset and 16-byte aligned.
pub fn std140_span_covers(
  member_end : Int32,
) -> Int32 where {
  proof_require: member_end >= 0 && member_end <= 1073741808,
  proof_ensure: span => span >= member_end && span % 16 == 0,
} {
  let rem = member_end % 16
  if rem == 0 {
    member_end
  } else {
    member_end + (16 - rem)
  }
}
