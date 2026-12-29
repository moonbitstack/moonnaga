// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
fn words_to_bytes(words : Array[UInt32]) -> Bytes {
  let arr : Array[Byte] = []
  for w in words {
    arr.push((w & 0xFFU).to_byte())
    arr.push(((w >> 8) & 0xFFU).to_byte())
    arr.push(((w >> 16) & 0xFFU).to_byte())
    arr.push(((w >> 24) & 0xFFU).to_byte())
  }
  Bytes::from_array(arr)
}

///|
test "parse_spirv decodes minimal compute module" {
  // Magic, Version 1.3, Generator, Bound 10, Schema 0
  let words : Array[UInt32] = [
    0x07230203U,
    0x00010300U,
    0U,
    10U,
    0U,
    // OpEntryPoint GLCompute(5), %3, "main"
    (5U << 16) | 15U,
    5U,
    3U,
    0x6E69616DU,
    0U,
    // OpExecutionMode %3 LocalSize(17) 8 4 1
    (6U << 16) | 16U,
    3U,
    17U,
    8U,
    4U,
    1U,
    // OpTypeVoid %1
    (2U << 16) | 19U,
    1U,
    // OpTypeFunction %2 %1
    (3U << 16) | 33U,
    2U,
    1U,
    // OpFunction %1 %3 0 %2
    (5U << 16) | 54U,
    1U,
    3U,
    0U,
    2U,
    // OpLabel %4
    (2U << 16) | 248U,
    4U,
    // OpReturn
    (1U << 16) | 253U,
    // OpFunctionEnd
    (1U << 16) | 56U,
  ]
  let shader = @spv.parse_spirv(words_to_bytes(words))
  assert_eq(shader.entry_points.length(), 1)
  assert_eq(shader.entry_points[0].name, "main")
  assert_eq(shader.entry_points[0].workgroup_size, [8, 4, 1])
}

///|
test "parse_spirv rejects bad magic and truncated input" {
  let mut bad_magic = false
  ignore(@spv.parse_spirv(words_to_bytes([0xDEADBEEFU, 0U, 0U, 1U, 0U]))) catch {
    @spv.BadMagic(0xDEADBEEFU) => bad_magic = true
    _ => ()
  }
  assert_true(bad_magic)
  let mut truncated = false
  ignore(@spv.parse_spirv(Bytes::from_array([0, 1, 2, 3]))) catch {
    @spv.Truncated => truncated = true
    _ => ()
  }
  assert_true(truncated)
}
