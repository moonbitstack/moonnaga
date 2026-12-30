///|
test "HLSL backend emits RWStructuredBuffer, float16_t, and WaveActiveSum" {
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
  let hlsl = @hlsl.write_module(shader, info)
  assert_true(hlsl.contains("[numthreads(64, 1, 1)]"))
  assert_true(hlsl.contains("RWStructuredBuffer<float16_t>"))
  assert_true(hlsl.contains("WaveActiveSum("))
}

///|
test "HLSL backend supports binding map, raw buffers, and std140 helpers" {
  let mb = @build.ModuleBuilder::new()
  let f32_ty = mb.ty_f32()
  let vec3_ty = mb.ty_vec(@moonnaga.Tri, @moonnaga.scalar_f32)
  let st = mb.ty_struct(
    "Uniforms",
    [("pos", vec3_ty, 0), ("w", f32_ty, 16)],
    span=32,
  )
  let _u = mb.add_uniform_buffer("uni", group=0, binding=0, ty=st)
  let _inp = mb.add_storage_buffer(
    "inp",
    group=1,
    binding=0,
    elem_ty=f32_ty,
    stride=4,
    read_only=true,
  )
  let _outp = mb.add_storage_buffer(
    "outp",
    group=1,
    binding=1,
    elem_ty=f32_ty,
    stride=4,
  )
  mb.add_compute_entry("main", (32, 1, 1), fn(fb) {
    fb.workgroup_barrier()
    fb.return_void()
  })
  let shader = mb.finish()
  let info = @valid.validate(shader, capabilities=@valid.capabilities_all).unwrap()

  let bmap = @hlsl.HlslBindingMap::new()
  bmap.set(0, 0, 2, 0)
  bmap.set(1, 0, 5, 3)
  bmap.set(1, 1, 6, 3)
  let opts : @hlsl.HlslOptions = {
    ..@hlsl.HlslOptions::default(),
    shader_model: "6.6",
    binding_map: bmap,
    use_raw_buffers: true,
    emit_std140_helpers: true,
  }
  let hlsl = @hlsl.write_module_with(shader, info, opts)
  assert_true(hlsl.contains("// HLSL SM 6.6"))
  assert_true(
    hlsl.contains("ConstantBuffer<Uniforms> uni : register(b2, space0);"),
  )
  assert_true(hlsl.contains("ByteAddressBuffer inp : register(t5, space3);"))
  assert_true(hlsl.contains("RWByteAddressBuffer outp : register(u6, space3);"))
  assert_true(hlsl.contains("uint _pad0[1];"))
  assert_true(hlsl.contains("Uniforms _construct_Uniforms("))
  assert_true(hlsl.contains("GroupMemoryBarrierWithGroupSync();"))
}
