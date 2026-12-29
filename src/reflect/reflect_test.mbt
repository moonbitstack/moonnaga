// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "reflect_struct computes exact std140 member offsets" {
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
    name: Some("Params"),
    inner: @moonnaga.Struct({
      members: [
        {
          name: "scale",
          ty: f32_ty,
          binding: None,
          offset: 0,
          interpolate: None,
        },
        {
          name: "dir",
          ty: vec3_ty,
          binding: None,
          offset: 0,
          interpolate: None,
        },
      ],
      span: 0,
    }),
  })
  let layout = @reflect.reflect_struct(shader, s_ty, @opt.Std140).unwrap()
  assert_eq(layout.size, 32)
  assert_eq(layout.alignment, 16)
  assert_eq(layout.members[0].offset, 0)
  assert_eq(layout.members[1].offset, 16)
}

///|
test "reflect_module collects bindings and entry point interfaces" {
  let shader = @moonnaga.Module::new()
  let f32_ty = shader.types.add({
    name: None,
    inner: @moonnaga.Scalar(@moonnaga.scalar_f32),
  })
  let g_h = shader.global_variables.add({
    name: Some("buf"),
    space: @moonnaga.Storage(@moonnaga.ReadWrite),
    binding: Some({ group: 0, binding: 1, }),
    ty: f32_ty,
    init: None,
  })
  let func = @moonnaga.Function::new()
  ignore(func.expressions.add(@moonnaga.GlobalVariable(g_h)))
  func.expr_types.push(f32_ty)
  func.expr_spaces.push(Some(@moonnaga.Storage(@moonnaga.ReadWrite)))
  let fn_h = shader.functions.add({ ..func, name: Some("cs_main"), })
  shader.entry_points.push({
    name: "cs_main",
    stage: @moonnaga.Compute,
    early_depth_test: None,
    workgroup_size: [64, 1, 1],
    workgroup_size_overrides: [None, None, None],
    function: fn_h,
  })
  let refl = @reflect.reflect_module(shader)
  assert_eq(refl.bindings.length(), 1)
  assert_eq(refl.bindings[0].group, 0)
  assert_eq(refl.bindings[0].binding, 1)
  assert_eq(refl.entries.length(), 1)
  assert_eq(refl.entries[0].bindings.length(), 1)
  assert_eq(refl.entries[0].workgroup_size[0], 64)
}
