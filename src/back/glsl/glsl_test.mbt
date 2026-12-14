///|
test "GLSL backend emits #version 450 core, f16 extensions, and subgroupAdd" {
  let mb = @build.ModuleBuilder::new()
  let f16_ty = mb.ty_f16()
  let uvec3 = mb.ty_vec(@moonnaga.Tri, @moonnaga.scalar_u32)
  let inp = mb.add_storage_buffer(
    "inp",
    group=0,
    binding=0,
    elem_ty=f16_ty,
    stride=2,
    read_only=true,
  )
  let outp = mb.add_storage_buffer(
    "outp",
    group=0,
    binding=1,
    elem_ty=f16_ty,
    stride=2,
  )
  mb.add_compute_entry("main", (64, 1, 1), fn(fb) {
    let gid = fb.add_builtin_arg("gid", uvec3, @moonnaga.GlobalInvocationId)
    let idx = fb.access_index(gid, 0)
    let val = fb.load(fb.access(fb.global_ptr(inp), idx))
    let sum = fb.subgroup(@moonnaga.Add, arg=val)
    fb.store(fb.access(fb.global_ptr(outp), idx), sum)
    fb.return_void()
  })
  let shader = mb.finish()
  let info = @valid.validate(shader, capabilities=@valid.capabilities_all).unwrap()
  let glsl = @glsl.write_module(shader, info)
  assert_true(glsl.contains("#version 450 core"))
  assert_true(glsl.contains("GL_EXT_shader_explicit_arithmetic_types_float16"))
  assert_true(glsl.contains("GL_KHR_shader_subgroup_arithmetic"))
  assert_true(glsl.contains("subgroupAdd("))
}
