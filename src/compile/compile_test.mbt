///|
priv struct CustomCudaBackend {
  arch : String
}

///|
impl @compile.Backend for CustomCudaBackend with fn name(_self) {
  "cuda"
}

///|
impl @compile.Backend for CustomCudaBackend with fn emit(self, shader, _info) {
  let ep = shader.entry_points[0].name
  @utf8.encode("// ptx " + self.arch + " " + ep)
}

///|
test "BackendRegistry compiles all 5 built-ins and registers custom Backend" {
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

  let reg = @compile.BackendRegistry::standard()
  assert_eq(reg.names().length(), 5)
  assert_true(reg.compile_text("wgsl", shader, info).contains("enable f16;"))
  assert_true(reg.compile("spirv", shader, info).length() > 20)
  assert_true(reg.compile_text("msl", shader, info).contains("simd_sum("))
  assert_true(reg.compile_text("hlsl", shader, info).contains("WaveActiveSum("))
  assert_true(reg.compile_text("glsl", shader, info).contains("subgroupAdd("))

  reg.register(CustomCudaBackend::{ arch: "sm_90", })
  assert_eq(reg.names().length(), 6)
  assert_eq(reg.compile_text("cuda", shader, info), "// ptx sm_90 main")

  // Override built-in `"wgsl"` and verify dedup keeps 6 entries
  reg.register(CustomCudaBackend::{ arch: "wgsl_override", })
  assert_eq(reg.names().length(), 6)
  let reg2 = @compile.BackendRegistry::standard()
  reg2.register(@compile.WgslBackend::new())
  assert_eq(reg2.names().length(), 5)
}
