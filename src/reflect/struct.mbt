// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Exact byte layout of one struct member.
#derive(Eq, Debug)
pub(all) struct MemberLayout {
  name : String
  offset : Int32
  size : Int32
  alignment : Int32
}

///|
/// Exact byte layout of a struct type under `std140` or `std430`.
#derive(Eq, Debug)
pub(all) struct StructLayout {
  name : String
  size : Int32
  alignment : Int32
  members : Array[MemberLayout]
}

///|
/// Reflect the exact byte offset, size, and alignment of every member in a struct.
pub fn reflect_struct(
  shader : @moonnaga.Module,
  handle : @moonnaga.Handle,
  rule : @opt.LayoutRule,
) -> StructLayout? {
  let ty = shader.types.get(handle)
  match ty.inner {
    @moonnaga.Struct(s) => {
      let mut offset : Int32 = 0
      let mut max_align : Int32 = match rule {
        @opt.Std140 => 16
        @opt.Std430 => 1
      }
      let members : Array[MemberLayout] = []
      for m in s.members {
        let ml = @opt.compute_layout(shader, m.ty, rule)
        if ml.alignment > max_align {
          max_align = ml.alignment
        }
        offset = @moonnaga.align_to(offset, ml.alignment)
        members.push({
          name: m.name,
          offset,
          size: ml.size,
          alignment: ml.alignment,
        })
        offset += ml.size
      }
      let size = @moonnaga.align_to(offset, max_align)
      Some({
        name: ty.name.unwrap_or("<anonymous>"),
        size,
        alignment: max_align,
        members,
      })
    }
    _ => None
  }
}
