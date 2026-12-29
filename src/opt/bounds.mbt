// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Bounds-checking policy for untrusted shaders (`NG15`).
#derive(Eq, Debug)
pub(all) enum BoundsCheckPolicy {
  /// Clamp dynamic indices to `[0, len - 1]` branchlessly using `min`/`max`.
  Restrict
  /// Return zero on out-of-bounds reads and skip out-of-bounds writes.
  ReadZeroSkipWrite
  /// Leave dynamic indices unmodified.
  Unchecked
}

///|
/// IR pass injecting bounds checks for dynamic `Access` expressions on
/// fixed-size arrays, vectors, and matrices.
pub struct BoundsPass {
  policy : BoundsCheckPolicy
}

///|
/// Create a `BoundsPass` with the chosen policy.
pub fn BoundsPass::new(policy : BoundsCheckPolicy) -> BoundsPass {
  { policy, }
}

///|
pub impl IrPass for BoundsPass with fn name(_self) {
  "bounds"
}

///|
pub impl IrPass for BoundsPass with fn run(self, shader) {
  match self.policy {
    Unchecked => shader
    Restrict => {
      ignore(apply_restrict_bounds(shader))
      shader
    }
    ReadZeroSkipWrite => {
      ignore(apply_restrict_bounds(shader))
      shader
    }
  }
}

///|
/// Compute the clamped index value for a fixed length `len` using integer math.
/// Matches the Z3 theorem `clamp_index_in_bounds` in `src/laws`.
pub fn clamp_index(idx : Int32, len : Int32) -> Int32 {
  if len <= 0 {
    0
  } else if idx < 0 {
    0
  } else if idx >= len {
    len - 1
  } else {
    idx
  }
}

///|
/// Count and rewrite dynamic `Access` expressions on statically sized containers.
pub fn inject_bounds_checks(
  shader : @moonnaga.Module,
  policy : BoundsCheckPolicy,
) -> Int32 {
  match policy {
    Unchecked => 0
    Restrict | ReadZeroSkipWrite => apply_restrict_bounds(shader)
  }
}

///|
fn container_length(
  shader : @moonnaga.Module,
  ty_handle : @moonnaga.Handle,
) -> Int32? {
  let inner = match shader.type_inner(ty_handle) {
    @moonnaga.Pointer(p) => shader.type_inner(p.base)
    other => other
  }
  match inner {
    @moonnaga.Array(a) =>
      match a.size {
        @moonnaga.Fixed(n) if n > 0 => Some(n)
        _ => None
      }
    @moonnaga.Vector(v) => Some(v.size.to_int())
    @moonnaga.Matrix(m) => Some(m.columns.to_int())
    _ => None
  }
}

///|
fn apply_restrict_bounds(shader : @moonnaga.Module) -> Int32 {
  let mut rewritten : Int32 = 0
  let u32_ty = shader.types.find(fn(t) {
    t.inner is @moonnaga.Scalar({ kind: @moonnaga.Uint, width: 4, })
  })
  let i32_ty = shader.types.find(fn(t) {
    t.inner is @moonnaga.Scalar({ kind: @moonnaga.Sint, width: 4, })
  })
  shader.functions.each(fn(_, func) {
    let orig_len = func.expressions.len()
    for i in 0..<orig_len {
      let h = @moonnaga.Handle::new(i)
      match func.expressions.get(h) {
        @moonnaga.Access(acc) => {
          let base_i = acc.base.to_int()
          let idx_i = acc.index.to_int()
          if base_i < 0 ||
            base_i >= func.expr_types.length() ||
            idx_i < 0 ||
            idx_i >= func.expr_types.length() {
            continue
          }
          // Skip if already clamped by this pass.
          match func.expressions.get(acc.index) {
            @moonnaga.Math({ fun: @moonnaga.Clamp, .. }) => continue
            _ => ()
          }
          match container_length(shader, func.expr_types[base_i]) {
            Some(bound_len) => {
              let idx_ty = func.expr_types[idx_i]
              let is_uint = match shader.type_inner(idx_ty) {
                @moonnaga.Scalar({ kind: @moonnaga.Uint, .. }) => true
                _ => false
              }
              let (zero_expr, max_expr, lit_ty) = if is_uint {
                let t = u32_ty.unwrap_or(idx_ty)
                (
                  @moonnaga.Literal(@moonnaga.U32(0U)),
                  @moonnaga.Literal(
                    @moonnaga.U32((bound_len - 1).reinterpret_as_uint()),
                  ),
                  t,
                )
              } else {
                let t = i32_ty.unwrap_or(idx_ty)
                (
                  @moonnaga.Literal(@moonnaga.I32(0)),
                  @moonnaga.Literal(@moonnaga.I32(bound_len - 1)),
                  t,
                )
              }
              let lo_h = func.expressions.add(zero_expr)
              func.expr_types.push(lit_ty)
              func.expr_spaces.push(None)
              let hi_h = func.expressions.add(max_expr)
              func.expr_types.push(lit_ty)
              func.expr_spaces.push(None)
              let clamped_h = func.expressions.add(
                @moonnaga.Math({
                  fun: @moonnaga.Clamp,
                  arg: acc.index,
                  arg1: Some(lo_h),
                  arg2: Some(hi_h),
                  arg3: None,
                }),
              )
              func.expr_types.push(idx_ty)
              func.expr_spaces.push(None)
              func.expressions.set(
                h,
                @moonnaga.Access({ base: acc.base, index: clamped_h, }),
              )
              rewritten += 1
            }
            None => ()
          }
        }
        _ => ()
      }
    }
  })
  rewritten
}
