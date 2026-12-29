// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Specialize pipeline-overridable constants (`override`) inside a module.
///
/// Replaces every matching `Expression::Override` reference with its concrete
/// `Literal` value and folds `workgroup_size_overrides` on entry points.
/// Returns the total number of override references specialized.
pub fn specialize_overrides(
  shader : @moonnaga.Module,
  values : Map[String, @moonnaga.Literal],
) -> Int32 {
  let mut replaced : Int32 = 0
  let ov_map : Map[Int32, @moonnaga.Literal] = Map([])
  shader.overrides.each(fn(h, ov) {
    match values.get(ov.name) {
      Some(lit) => ov_map[h.to_int()] = lit
      None => ()
    }
  })
  if ov_map.is_empty() {
    return 0
  }
  shader.functions.each(fn(_, func) {
    for i in 0..<func.expressions.len() {
      let h = @moonnaga.Handle::new(i)
      match func.expressions.get(h) {
        @moonnaga.Override(oh) =>
          match ov_map.get(oh.to_int()) {
            Some(lit) => {
              func.expressions.set(h, @moonnaga.Literal(lit))
              replaced += 1
            }
            None => ()
          }
        _ => ()
      }
    }
  })
  for i in 0..<shader.entry_points.length() {
    let ep = shader.entry_points[i]
    let new_wg = ep.workgroup_size.copy()
    let new_ov = ep.workgroup_size_overrides.copy()
    for axis in 0..<3 {
      match new_ov[axis] {
        Some(oh) =>
          match ov_map.get(oh.to_int()) {
            Some(@moonnaga.U32(v)) => {
              new_wg[axis] = v.reinterpret_as_int()
              new_ov[axis] = None
              replaced += 1
            }
            Some(@moonnaga.I32(v)) => {
              new_wg[axis] = v
              new_ov[axis] = None
              replaced += 1
            }
            Some(@moonnaga.AbstractInt(v)) => {
              new_wg[axis] = v.to_int()
              new_ov[axis] = None
              replaced += 1
            }
            _ => ()
          }
        None => ()
      }
    }
    shader.entry_points[i] = {
      name: ep.name,
      stage: ep.stage,
      early_depth_test: ep.early_depth_test,
      workgroup_size: new_wg,
      workgroup_size_overrides: new_ov,
      function: ep.function,
    }
  }
  replaced
}
