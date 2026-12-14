// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
fn hex(byte : Byte) -> String {
  let digits = "0123456789abcdef"
  let value = byte.to_int()
  let high = digits.to_array()[value / 16]
  let low = digits.to_array()[value % 16]
  String::from_array([high, low])
}

///|
#coverage.skip
fn main {
  let mb = @build.ModuleBuilder::new()
  let f16_ty = mb.ty_f16()
  let uvec3_ty = mb.ty_vec(@moonnaga.Tri, @moonnaga.scalar_u32)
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
  mb.add_compute_entry("main", (32, 1, 1), fn(fb) {
    let gid = fb.add_builtin_arg("gid", uvec3_ty, @moonnaga.GlobalInvocationId)
    let idx = fb.access_index(gid, 0)
    let val = fb.load(fb.access(fb.global_ptr(inp), idx))
    let sum = fb.subgroup(@moonnaga.Add, arg=val)
    fb.store(fb.access(fb.global_ptr(outp), idx), sum)
    fb.return_void()
  })
  let shader = mb.finish()
  let info = match
    @valid.validate(shader, capabilities=@valid.capabilities_all) {
    Ok(info) => info
    Err(error) => {
      println("invalid: \{error.message}")
      return
    }
  }
  let reg = @compile.BackendRegistry::standard()
  let spv_bytes = reg.compile("spirv", shader, info) catch {
    @compile.Failed(msg) => {
      println("spirv error: \{msg}")
      return
    }
  }
  let buf = StringBuilder()
  for b in spv_bytes {
    buf.write_string(hex(b))
  }
  println(buf.to_string())
  let glsl_text = reg.compile_text("glsl", shader, info) catch {
    @compile.Failed(msg) => {
      println("glsl error: \{msg}")
      return
    }
  }
  println("---GLSL-BEGIN---")
  println(glsl_text)
  println("---GLSL-END---")
}
