// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
fn hlsl_emit_func_body(
  shader : @moonnaga.Module,
  func : @moonnaga.Function,
  options : HlslOptions,
  out : Array[String],
) -> Unit {
  if options.zero_init_workgroup_memory {
    for i = 0; i < shader.global_variables.len(); i = i + 1 {
      let g = shader.global_variables.get(@moonnaga.Handle::new(i))
      if g.space == @moonnaga.WorkGroup {
        let gname = g.name.unwrap_or("g" + i.to_string())
        out.push("  // zero-init groupshared: " + gname)
      }
    }
  }
  for i = 0; i < func.local_variables.len(); i = i + 1 {
    let lv = func.local_variables.get(@moonnaga.Handle::new(i))
    let lname = lv.name.unwrap_or("v" + i.to_string())
    out.push("  " + hlsl_type(shader, lv.ty) + " " + lname + ";")
  }
  let names : Map[Int32, String] = Map([])
  for s in func.body {
    hlsl_stmt(shader, func, names, s, "  ", out)
  }
}

///|
/// Translate a validated `@moonnaga.Module` into HLSL SM 6.x source with options.
pub fn write_module_with(
  shader : @moonnaga.Module,
  _info : @valid.ModuleInfo,
  options : HlslOptions,
) -> String {
  let out : Array[String] = ["// HLSL SM " + options.shader_model, ""]
  for i = 0; i < shader.types.len(); i = i + 1 {
    let ty = shader.types.get(@moonnaga.Handle::new(i))
    match (ty.name, ty.inner) {
      (Some(name), Struct(st)) =>
        hlsl_struct_decl(shader, name, st, options.emit_std140_helpers, out)
      _ => ()
    }
  }
  let res_start = out.length()
  for i = 0; i < shader.global_variables.len(); i = i + 1 {
    let g = shader.global_variables.get(@moonnaga.Handle::new(i))
    match hlsl_resource_decl(shader, g, i, options) {
      Some(decl) => out.push(decl)
      None => ()
    }
  }
  if out.length() > res_start {
    out.push("")
  }
  for i = 0; i < shader.functions.len(); i = i + 1 {
    let f = shader.functions.get(@moonnaga.Handle::new(i))
    match f.name {
      None => ()
      Some(fname) => {
        let is_ep = shader.entry_points.any(fn(ep) { ep.function.to_int() == i })
        if is_ep {
          continue
        }
        let ret = match f.result.ty {
          Some(ty) => hlsl_type(shader, ty)
          None => "void"
        }
        let params : Array[String] = []
        for j = 0; j < f.arguments.length(); j = j + 1 {
          let arg = f.arguments[j]
          let aname = arg.name.unwrap_or("arg" + j.to_string())
          params.push(hlsl_type(shader, arg.ty) + " " + aname)
        }
        out.push(ret + " " + fname + "(" + params.join(", ") + ") {")
        hlsl_emit_func_body(shader, f, options, out)
        out.push("}")
        out.push("")
      }
    }
  }
  for ep in shader.entry_points {
    if ep.stage == @moonnaga.Compute {
      let wx = ep.workgroup_size[0]
      let wy = ep.workgroup_size[1]
      let wz = ep.workgroup_size[2]
      out.push("[numthreads(\{wx}, \{wy}, \{wz})]")
    }
    let ep_func = shader.functions.get(ep.function)
    let ret_ty = match ep_func.result.ty {
      Some(ty) => hlsl_type(shader, ty)
      None => "void"
    }
    let ret_sem = match ep_func.result.ty {
      Some(_) => hlsl_binding_semantic(ep_func.result.binding, true)
      None => ""
    }
    let params : Array[String] = []
    for i = 0; i < ep_func.arguments.length(); i = i + 1 {
      let arg = ep_func.arguments[i]
      let aname = arg.name.unwrap_or("arg" + i.to_string())
      let sem = hlsl_binding_semantic(arg.binding, false)
      params.push(hlsl_type(shader, arg.ty) + " " + aname + sem)
    }
    out.push(
      ret_ty + " " + ep.name + "(" + params.join(", ") + ")" + ret_sem + " {",
    )
    hlsl_emit_func_body(shader, ep_func, options, out)
    out.push("}")
  }
  out.join("\n") + "\n"
}

///|
/// Translate a validated `@moonnaga.Module` into HLSL SM 6.0+ source.
pub fn write_module(
  shader : @moonnaga.Module,
  info : @valid.ModuleInfo,
) -> String {
  write_module_with(shader, info, HlslOptions::default())
}
