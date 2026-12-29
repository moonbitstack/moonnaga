// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "link_modules combines modules and detects binding conflicts" {
  let a = @moonnaga.Module::new()
  let af = a.types.add({
    name: None,
    inner: @moonnaga.Scalar(@moonnaga.scalar_f32),
  })
  ignore(
    a.global_variables.add({
      name: Some("ga"),
      space: @moonnaga.Uniform,
      binding: Some({ group: 0, binding: 0, }),
      ty: af,
      init: None,
    }),
  )
  let fa = a.functions.add({ ..@moonnaga.Function::new(), name: Some("fa"), })
  a.entry_points.push({
    name: "ep_a",
    stage: @moonnaga.Compute,
    early_depth_test: None,
    workgroup_size: [1, 1, 1],
    workgroup_size_overrides: [None, None, None],
    function: fa,
  })
  let b = @moonnaga.Module::new()
  let bf = b.types.add({
    name: None,
    inner: @moonnaga.Scalar(@moonnaga.scalar_f32),
  })
  ignore(
    b.global_variables.add({
      name: Some("gb"),
      space: @moonnaga.Uniform,
      binding: Some({ group: 0, binding: 1, }),
      ty: bf,
      init: None,
    }),
  )
  let fb = b.functions.add({ ..@moonnaga.Function::new(), name: Some("fb"), })
  b.entry_points.push({
    name: "ep_b",
    stage: @moonnaga.Compute,
    early_depth_test: None,
    workgroup_size: [1, 1, 1],
    workgroup_size_overrides: [None, None, None],
    function: fb,
  })
  let linked = @link.link_modules([a, b])
  assert_eq(linked.global_variables.len(), 2)
  assert_eq(linked.entry_points.length(), 2)
  assert_eq(linked.entry_points[1].function.to_int(), 1)
  let c = @moonnaga.Module::new()
  let cf = c.types.add({
    name: None,
    inner: @moonnaga.Scalar(@moonnaga.scalar_f32),
  })
  ignore(
    c.global_variables.add({
      name: Some("gc"),
      space: @moonnaga.Uniform,
      binding: Some({ group: 0, binding: 0, }),
      ty: cf,
      init: None,
    }),
  )
  let mut saw_conflict = false
  ignore(@link.link_modules([a, c])) catch {
    @link.BindingConflict(0, 0) => saw_conflict = true
    _ => ()
  }
  assert_true(saw_conflict)
}

///|
test "specialize_overrides replaces expressions and workgroup size" {
  let shader = @moonnaga.Module::new()
  let u32_ty = shader.types.add({
    name: None,
    inner: @moonnaga.Scalar(@moonnaga.scalar_u32),
  })
  let ov = shader.overrides.add({ name: "TILE", ty: u32_ty, init: None, })
  let func = @moonnaga.Function::new()
  let ov_expr = func.expressions.add(@moonnaga.Override(ov))
  func.expr_types.push(u32_ty)
  func.expr_spaces.push(None)
  let fh = shader.functions.add(func)
  shader.entry_points.push({
    name: "main",
    stage: @moonnaga.Compute,
    early_depth_test: None,
    workgroup_size: [1, 1, 1],
    workgroup_size_overrides: [Some(ov), None, None],
    function: fh,
  })
  let count = @link.specialize_overrides(
    shader,
    Map([("TILE", @moonnaga.Literal::U32(32U))]),
  )
  assert_eq(count, 2)
  assert_eq(shader.entry_points[0].workgroup_size[0], 32)
  assert_eq(shader.entry_points[0].workgroup_size_overrides[0], None)
  match shader.functions.get(fh).expressions.get(ov_expr) {
    @moonnaga.Literal(@moonnaga.U32(32U)) => ()
    _ => fail("expected U32(32)")
  }
}
