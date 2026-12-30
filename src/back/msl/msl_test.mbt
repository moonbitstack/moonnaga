///|
test "MSL backend emits half, simd_sum, and thread_position_in_grid" {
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
  let msl = @msl.write_module(shader, info)
  assert_true(msl.contains("kernel void main("))
  assert_true(msl.contains("half*"))
  assert_true(msl.contains("simd_sum("))
  assert_true(msl.contains("[[thread_position_in_grid]]"))
}

///|
test "MSL backend supports binding map, argument buffers, and packed_float3" {
  let mb = @build.ModuleBuilder::new()
  let f32_ty = mb.ty_f32()
  let vec3_ty = mb.ty_vec(@moonnaga.Tri, @moonnaga.scalar_f32)
  let st = mb.ty_struct(
    "Params",
    [("pos", vec3_ty, 0), ("scale", f32_ty, 16)],
    span=32,
  )
  let _u = mb.add_uniform_buffer("params", group=0, binding=0, ty=st)
  let _o = mb.add_storage_buffer(
    "outp",
    group=1,
    binding=2,
    elem_ty=f32_ty,
    stride=4,
  )
  mb.add_compute_entry("main", (1, 1, 1), fn(fb) {
    fb.workgroup_barrier()
    fb.subgroup_barrier()
    fb.return_void()
  })
  let shader = mb.finish()
  let info = @valid.validate(shader, capabilities=@valid.capabilities_all).unwrap()

  let bmap = @msl.MslBindingMap::new()
  bmap.set_buffer(0, 0, 7)
  bmap.set_buffer(1, 2, 11)
  let opts : @msl.MslOptions = {
    ..@msl.MslOptions::default(),
    version: "3.1",
    binding_map: bmap,
    pack_vec3: true,
    zero_init_workgroup_memory: true,
  }
  let msl = @msl.write_module_with(shader, info, opts)
  assert_true(msl.contains("// MSL 3.1"))
  assert_true(msl.contains("packed_float3 pos;"))
  assert_true(msl.contains("_pad0[4];"))
  assert_true(msl.contains("[[buffer(7)]]"))
  assert_true(msl.contains("[[buffer(11)]]"))
  assert_true(msl.contains("threadgroup_barrier(mem_flags::mem_threadgroup);"))
  assert_true(msl.contains("simdgroup_barrier(mem_flags::mem_threadgroup);"))

  let ab_opts : @msl.MslOptions = {
    ..opts,
    argument_buffers: true,
    argument_buffer_index: 3,
  }
  let ab_msl = @msl.write_module_with(shader, info, ab_opts)
  assert_true(ab_msl.contains("struct ArgumentBuffer {"))
  assert_true(ab_msl.contains("[[id(0)]];"))
  assert_true(ab_msl.contains("[[id(1)]];"))
  assert_true(ab_msl.contains("constant ArgumentBuffer& args [[buffer(3)]]"))
}
