///|
test "ModuleBuilder builds a valid f16 + subgroupAdd compute kernel" {
  let mb = @build.ModuleBuilder::new()
  let f16_ty = mb.ty_f16()
  let uvec3_ty = mb.ty_vec(@moonnaga.Tri, @moonnaga.scalar_u32)
  let input = mb.add_storage_buffer(
    "inp",
    group=0,
    binding=0,
    elem_ty=f16_ty,
    stride=2,
    read_only=true,
  )
  let output = mb.add_storage_buffer(
    "outp",
    group=0,
    binding=1,
    elem_ty=f16_ty,
    stride=2,
    read_only=false,
  )
  mb.add_compute_entry("main", (64, 1, 1), fn(fb) {
    let gid = fb.add_builtin_arg("gid", uvec3_ty, @moonnaga.GlobalInvocationId)
    let idx = fb.access_index(gid, 0)
    let in_ptr = fb.access(fb.global_ptr(input), idx)
    let val = fb.load(in_ptr)
    let sum = fb.subgroup(@moonnaga.Add, arg=val)
    let out_ptr = fb.access(fb.global_ptr(output), idx)
    fb.store(out_ptr, sum)
    fb.return_void()
  })
  let shader = mb.finish()

  // Fails default capabilities, passes with f16 + subgroups
  assert_true(@valid.validate(shader) is Err(_))
  let info = @valid.validate(shader, capabilities=@valid.capabilities_all).unwrap()
  let wgsl = @compile.write_wgsl(shader)
  assert_true(wgsl.contains("enable f16;"))
  assert_true(wgsl.contains("enable subgroups;"))
  assert_true(wgsl.contains("subgroupAdd("))
  let spv = @compile.write_spirv(shader, info)
  assert_true(spv.length() > 20)
}
