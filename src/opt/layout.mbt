// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Memory layout rules for buffer-backed structs and arrays.
#derive(Eq, Debug)
pub(all) enum LayoutRule {
  /// Uniform buffer layout (`vec3` aligned to 16 bytes, struct/array stride rounded to 16).
  Std140
  /// Storage buffer layout (tight array strides, struct aligned to max member alignment).
  Std430
}

///|
/// Computed layout metrics for a type under a specific `LayoutRule`.
#derive(Eq, Debug)
pub(all) struct TypeLayout {
  size : Int32
  alignment : Int32
  stride : Int32
}

///|
/// Compute the exact WGSL/Vulkan byte size, alignment, and array stride for `handle`.
pub fn compute_layout(
  shader : @moonnaga.Module,
  handle : @moonnaga.Handle,
  rule : LayoutRule,
) -> TypeLayout {
  match shader.type_inner(handle) {
    @moonnaga.Scalar(s) => {
      let w = if s.kind == @moonnaga.Bool { 4 } else { s.width }
      { size: w, alignment: w, stride: w, }
    }
    @moonnaga.Atomic(_) => { size: 4, alignment: 4, stride: 4, }
    @moonnaga.Vector(v) => {
      let w = v.scalar.width
      let n = v.size.to_int()
      let align = @moonnaga.vector_alignment(w, n)
      let size = n * w
      let stride = match rule {
        Std140 => @moonnaga.align_to(size, align)
        Std430 => @moonnaga.align_to(size, align)
      }
      { size, alignment: align, stride, }
    }
    @moonnaga.Matrix(m) => {
      let w = m.scalar.width
      let rows = m.rows.to_int()
      let cols = m.columns.to_int()
      let col_align = @moonnaga.vector_alignment(w, rows)
      let align = match rule {
        Std140 => @moonnaga.align_to(col_align, 16)
        Std430 => col_align
      }
      let size = align * cols
      { size, alignment: align, stride: size, }
    }
    @moonnaga.Array(a) => {
      let elem = compute_layout(shader, a.base, rule)
      let raw_stride = @moonnaga.align_to(elem.size, elem.alignment)
      let stride = match rule {
        Std140 => @moonnaga.align_to(raw_stride, 16)
        Std430 => raw_stride
      }
      let align = match rule {
        Std140 => @moonnaga.align_to(elem.alignment, 16)
        Std430 => elem.alignment
      }
      let size = match a.size {
        @moonnaga.Fixed(count) => stride * count
        _ => 0
      }
      { size, alignment: align, stride, }
    }
    @moonnaga.Struct(s) => {
      let mut offset : Int32 = 0
      let mut max_align : Int32 = match rule {
        Std140 => 16
        Std430 => 1
      }
      for m in s.members {
        let ml = compute_layout(shader, m.ty, rule)
        if ml.alignment > max_align {
          max_align = ml.alignment
        }
        offset = @moonnaga.align_to(offset, ml.alignment) + ml.size
      }
      let total = @moonnaga.align_to(offset, max_align)
      { size: total, alignment: max_align, stride: total, }
    }
    _ => { size: 0, alignment: 1, stride: 0, }
  }
}

///|
/// Recompute and normalize explicit member offsets and array strides in place.
pub fn normalize_layouts(shader : @moonnaga.Module, rule : LayoutRule) -> Unit {
  for i in 0..<shader.types.len() {
    let h = @moonnaga.Handle::new(i)
    let ty = shader.types.get(h)
    match ty.inner {
      @moonnaga.Struct(s) => {
        let mut offset : Int32 = 0
        let mut max_align : Int32 = match rule {
          Std140 => 16
          Std430 => 1
        }
        let updated : Array[@moonnaga.StructMember] = []
        for m in s.members {
          let ml = compute_layout(shader, m.ty, rule)
          if ml.alignment > max_align {
            max_align = ml.alignment
          }
          offset = @moonnaga.align_to(offset, ml.alignment)
          updated.push({
            name: m.name,
            ty: m.ty,
            binding: m.binding,
            offset,
            interpolate: m.interpolate,
          })
          offset += ml.size
        }
        let span = @moonnaga.align_to(offset, max_align)
        shader.types.set(h, {
          name: ty.name,
          inner: @moonnaga.Struct({ members: updated, span, }),
        })
      }
      @moonnaga.Array(a) => {
        let layout = compute_layout(shader, h, rule)
        shader.types.set(h, {
          name: ty.name,
          inner: @moonnaga.Array({
            base: a.base,
            size: a.size,
            stride: layout.stride,
          }),
        })
      }
      _ => ()
    }
  }
}
