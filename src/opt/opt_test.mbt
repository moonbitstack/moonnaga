// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "clamp_index clamps out-of-range indices" {
  assert_eq(@opt.clamp_index(-5, 8), 0)
  assert_eq(@opt.clamp_index(0, 8), 0)
  assert_eq(@opt.clamp_index(3, 8), 3)
  assert_eq(@opt.clamp_index(7, 8), 7)
  assert_eq(@opt.clamp_index(999, 8), 7)
  assert_eq(@opt.clamp_index(1, 0), 0)
}

///|
test "BoundsPass rewrites dynamic array access with clamp" {
  let shader = @moonnaga.Module::new()
  let u32_ty = shader.types.add({
    name: None,
    inner: @moonnaga.Scalar(@moonnaga.scalar_u32),
  })
  let arr_ty = shader.types.add({
    name: None,
    inner: @moonnaga.Array({
      base: u32_ty,
      size: @moonnaga.Fixed(4),
      stride: 4,
    }),
  })
  let func = @moonnaga.Function::new()
  let base_h = func.expressions.add(@moonnaga.ZeroValue(arr_ty))
  func.expr_types.push(arr_ty)
  func.expr_spaces.push(None)
  let idx_h = func.expressions.add(@moonnaga.Literal(@moonnaga.U32(99U)))
  func.expr_types.push(u32_ty)
  func.expr_spaces.push(None)
  let acc_h = func.expressions.add(
    @moonnaga.Access({ base: base_h, index: idx_h, }),
  )
  func.expr_types.push(u32_ty)
  func.expr_spaces.push(None)
  ignore(shader.functions.add(func))
  let count = @opt.inject_bounds_checks(shader, @opt.Restrict)
  assert_eq(count, 1)
  assert_eq(@opt.inject_bounds_checks(shader, @opt.Restrict), 0)
  let updated = shader.functions.get(@moonnaga.Handle::new(0))
  match updated.expressions.get(acc_h) {
    @moonnaga.Access(a) =>
      match updated.expressions.get(a.index) {
        @moonnaga.Math({ fun: @moonnaga.Clamp, .. }) => ()
        _ => fail("expected Clamp")
      }
    _ => fail("expected Access")
  }
}

///|
test "DcePass drops unreachable functions and remaps entry points" {
  let shader = @moonnaga.Module::new()
  let dead = @moonnaga.Function::new()
  let _ = shader.functions.add({ ..dead, name: Some("dead"), })
  let live = @moonnaga.Function::new()
  let live_h = shader.functions.add({ ..live, name: Some("main"), })
  shader.entry_points.push({
    name: "main",
    stage: @moonnaga.Compute,
    early_depth_test: None,
    workgroup_size: [1, 1, 1],
    workgroup_size_overrides: [None, None, None],
    function: live_h,
  })
  let pipeline = @opt.PassPipeline::new()
    .add(@opt.DcePass::new())
    .add(@opt.LegalizePass::new())
  assert_eq(pipeline.names(), ["dce", "legalize"])
  let out = pipeline.run(shader)
  assert_eq(out.functions.len(), 1)
  assert_eq(out.entry_points[0].function.to_int(), 0)
  assert_eq(out.functions.get(@moonnaga.Handle::new(0)).name, Some("main"))
}

///|
test "compute_layout matches std140 vec3 alignment" {
  let shader = @moonnaga.Module::new()
  let f32_ty = shader.types.add({
    name: None,
    inner: @moonnaga.Scalar(@moonnaga.scalar_f32),
  })
  let vec3_ty = shader.types.add({
    name: None,
    inner: @moonnaga.Vector({
      size: @moonnaga.Tri,
      scalar: @moonnaga.scalar_f32,
    }),
  })
  let s_ty = shader.types.add({
    name: Some("Uniforms"),
    inner: @moonnaga.Struct({
      members: [
        { name: "a", ty: f32_ty, binding: None, offset: 0, interpolate: None, },
        { name: "b", ty: vec3_ty, binding: None, offset: 0, interpolate: None, },
      ],
      span: 0,
    }),
  })
  let layout = @opt.compute_layout(shader, s_ty, @opt.Std140)
  assert_eq(layout.alignment, 16)
  assert_eq(layout.size, 32)
}
