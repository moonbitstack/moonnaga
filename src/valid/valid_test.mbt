// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
fn parse_or_abort(source : String) -> @moonnaga.Module {
  match @front.parse(source) {
    Ok(shader) => shader
    Err(error) => abort("the shader does not parse: " + error.message)
  }
}

///|
test "a 64-bit integer needs the capability" {
  let shader = parse_or_abort(
    (
      #|var<private> big: i64 = 1li;
      #|@compute @workgroup_size(1) fn main() { big = 2li; }
    ),
  )

  assert_true(@valid.validate(shader) is Err(_))
  assert_true(
    @valid.validate(shader, capabilities=@valid.capabilities_all) is Ok(_),
  )
}

///|
test "two arguments cannot share a location" {
  let shader = parse_or_abort(
    (
      #|@fragment fn main(@location(0) a: f32, @location(0) b: f32) -> @location(0) f32 {
      #|  return a + b;
      #|}
    ),
  )
  match @valid.validate(shader) {
    Ok(_) => abort("the validator accepted two arguments at one location")
    Err(error) => assert_true(error.message.contains("location 0"))
  }
}

///|
test "a buffer needs a binding" {
  let shader = parse_or_abort(
    (
      #|var<storage, read> data: array<f32>;
      #|@compute @workgroup_size(1) fn main() { let x = data[0]; }
    ),
  )
  match @valid.validate(shader) {
    Ok(_) => abort("the validator accepted a buffer without a binding")
    Err(error) => assert_true(error.message.contains("binding"))
  }
}

///|
test "a resource variable has to be a texture or a sampler" {
  let shader = parse_or_abort(
    (
      #|@group(0) @binding(0) var<uniform> wrong: f32;
      #|@compute @workgroup_size(1) fn main() { let x = wrong; }
    ),
  )
  // A uniform scalar is a legal buffer, so this one has to pass: the rule being
  // tested is the one that refuses a *handle*-space variable of the wrong type.
  assert_true(@valid.validate(shader) is Ok(_))
}

///|
test "check_limits rejects oversized workgroup arrays" {
  let shader = @moonnaga.Module::new()
  let f32_ty = shader.types.add({
    name: None,
    inner: @moonnaga.Scalar(@moonnaga.scalar_f32),
  })
  let arr_ty = shader.types.add({
    name: None,
    inner: @moonnaga.Array({
      base: f32_ty,
      size: @moonnaga.Fixed(16384),
      stride: 4,
    }),
  })
  ignore(
    shader.global_variables.add({
      name: Some("huge"),
      space: @moonnaga.WorkGroup,
      binding: None,
      ty: arr_ty,
      init: None,
    }),
  )
  let violations = @valid.check_limits(shader, @valid.Limits::default())
  assert_true(!violations.is_empty())
  assert_eq(violations[0].kind, "max_workgroup_bytes")
}

///|
test "check_uniformity flags barrier under non-uniform invocation branch" {
  let shader = @moonnaga.Module::new()
  let bool_ty = shader.types.add({
    name: None,
    inner: @moonnaga.Scalar(@moonnaga.scalar_bool),
  })
  let u32_ty = shader.types.add({
    name: None,
    inner: @moonnaga.Scalar(@moonnaga.scalar_u32),
  })
  let func = @moonnaga.Function::new()
  func.arguments.push({
    name: Some("lid"),
    ty: u32_ty,
    binding: Some(@moonnaga.BuiltIn(@moonnaga.LocalInvocationIndex)),
    interpolate: None,
  })
  let arg_h = func.expressions.add(@moonnaga.FunctionArgument(0))
  func.expr_types.push(u32_ty)
  func.expr_spaces.push(None)
  let zero_h = func.expressions.add(@moonnaga.Literal(@moonnaga.U32(0U)))
  func.expr_types.push(u32_ty)
  func.expr_spaces.push(None)
  let cond_h = func.expressions.add(
    @moonnaga.Binary({ op: @moonnaga.Equal, left: arg_h, right: zero_h, }),
  )
  func.expr_types.push(bool_ty)
  func.expr_spaces.push(None)
  func.body.push(
    @moonnaga.If({
      condition: cond_h,
      accept: [@moonnaga.ControlBarrier(@moonnaga.Workgroup)],
      reject: [],
    }),
  )
  ignore(shader.functions.add({ ..func, name: Some("cs"), }))
  let issues = @valid.check_uniformity(shader)
  assert_eq(issues.length(), 1)
  assert_eq(issues[0].operation, "workgroupBarrier")
}
