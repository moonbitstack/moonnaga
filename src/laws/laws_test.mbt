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
}
