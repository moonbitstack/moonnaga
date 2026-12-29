// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "naga law invariants" {
  assert_eq(@laws.align_to_4(0), 0)
  assert_eq(@laws.align_to_4(5), 8)
  assert_eq(@laws.align_to_16(1), 16)
  assert_eq(@laws.align_to_16(16), 16)
  assert_true(@laws.handle_in_bounds(0, 4))
  assert_false(@laws.handle_in_bounds(4, 4))
  assert_eq(@laws.clamp_index_in_bounds(-3, 8), 0)
  assert_eq(@laws.clamp_index_in_bounds(99, 8), 7)
  assert_eq(@laws.clamp_index_idempotent(3, 8), 3)
  assert_eq(@laws.align_to_4_idempotent(12), 12)
  assert_eq(@laws.align_to_16_idempotent(32), 32)
  assert_eq(@laws.vec3_align_is_vec4(4), 16)
  assert_eq(@laws.spirv_string_words(0), 1)
  assert_eq(@laws.spirv_string_words(4), 2)
  assert_eq(@laws.binding_slot_injective(2, 5, 16), 37)
  assert_eq(@laws.compact_remap_valid(1, 5), 1)
  assert_eq(@laws.std140_span_covers(20), 32)
}
