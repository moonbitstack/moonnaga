// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
fn msl_param_for_global(
  shader : @moonnaga.Module,
  g : @moonnaga.GlobalVariable,
  idx : Int32,
  options : MslOptions,
) -> String? {
  let gname = g.name.unwrap_or("g" + idx.to_string())
  let ty_inner = shader.type_inner(g.ty)
  match (g.space, g.binding) {
    (Storage(Read), Some(b)) => {
      let slot = options.binding_map.buffer_slot(b.group, b.binding)
      Some(
        "const device " +
        msl_type(shader, g.ty, packed=options.pack_vec3) +
        " " +
        gname +
        " [[buffer(" +
        slot.to_string() +
        ")]]",
      )
    }
    (Storage(_), Some(b)) => {
      let slot = options.binding_map.buffer_slot(b.group, b.binding)
      Some(
        "device " +
        msl_type(shader, g.ty, packed=options.pack_vec3) +
        " " +
        gname +
        " [[buffer(" +
        slot.to_string() +
        ")]]",
      )
    }
    (Uniform, Some(b)) => {
      let slot = options.binding_map.buffer_slot(b.group, b.binding)
      Some(
        "constant " +
        msl_type(shader, g.ty, packed=options.pack_vec3) +
        "& " +
        gname +
        " [[buffer(" +
        slot.to_string() +
        ")]]",
      )
    }
    (PushConstant, _) =>
      Some(
        "constant " +
        msl_type(shader, g.ty, packed=options.pack_vec3) +
        "& " +
        gname +
        " [[buffer(0)]]",
      )
    (Handle, Some(b)) =>
      match ty_inner {
        Image(img) => {
          let slot = options.binding_map.texture_slot(b.group, b.binding)
          Some(
            msl_image_type(img) +
            " " +
            gname +
            " [[texture(" +
            slot.to_string() +
            ")]]",
          )
        }
        Sampler(_) => {
          let slot = options.binding_map.sampler_slot(b.group, b.binding)
          Some("sampler " + gname + " [[sampler(" + slot.to_string() + ")]]")
        }
        _ => None
      }
    _ => None
  }
}

///|
fn msl_emit_arg_buffer(
  shader : @moonnaga.Module,
  options : MslOptions,
  out : Array[String],
) -> Bool {
  let fields : Array[String] = []
  let mut id : Int32 = 0
  for i = 0; i < shader.global_variables.len(); i = i + 1 {
    let g = shader.global_variables.get(@moonnaga.Handle::new(i))
    let gname = g.name.unwrap_or("g" + i.to_string())
    let ty_inner = shader.type_inner(g.ty)
    match (g.space, g.binding) {
      (Storage(Read), Some(_)) => {
        fields.push(
          "  const device " +
          msl_type(shader, g.ty, packed=options.pack_vec3) +
          " " +
          gname +
          " [[id(" +
          id.to_string() +
          ")]];",
        )
        id = id + 1
      }
      (Storage(_), Some(_)) => {
        fields.push(
          "  device " +
          msl_type(shader, g.ty, packed=options.pack_vec3) +
          " " +
          gname +
          " [[id(" +
          id.to_string() +
          ")]];",
        )
        id = id + 1
      }
      (Uniform, Some(_)) => {
        fields.push(
          "  constant " +
          msl_type(shader, g.ty, packed=options.pack_vec3) +
          "& " +
          gname +
          " [[id(" +
          id.to_string() +
          ")]];",
        )
        id = id + 1
      }
      (Handle, Some(_)) =>
        match ty_inner {
          Image(img) => {
            fields.push(
              "  " +
              msl_image_type(img) +
              " " +
              gname +
              " [[id(" +
              id.to_string() +
              ")]];",
            )
            id = id + 1
          }
          Sampler(_) => {
            fields.push(
              "  sampler " + gname + " [[id(" + id.to_string() + ")]];",
            )
            id = id + 1
          }
          _ => ()
        }
      _ => ()
    }
  }
  if fields.is_empty() {
    return false
  }
  out.push("struct ArgumentBuffer {")
  for f in fields {
    out.push(f)
  }
  out.push("};")
  out.push("")
  true
}

///|
fn msl_emit_func_body(
  shader : @moonnaga.Module,
  func : @moonnaga.Function,
  options : MslOptions,
  out : Array[String],
) -> Unit {
  if options.zero_init_workgroup_memory {
    for i = 0; i < shader.global_variables.len(); i = i + 1 {
      let g = shader.global_variables.get(@moonnaga.Handle::new(i))
      if g.space == @moonnaga.WorkGroup {
        let gname = g.name.unwrap_or("g" + i.to_string())
        out.push("  // zero-init workgroup: " + gname)
      }
    }
  }
  for i = 0; i < func.local_variables.len(); i = i + 1 {
    let lv = func.local_variables.get(@moonnaga.Handle::new(i))
    let lname = lv.name.unwrap_or("v" + i.to_string())
    let ty = msl_type(shader, lv.ty)
    out.push("  " + ty + " " + lname + ";")
  }
  let names : Map[Int32, String] = Map([])
  for s in func.body {
    msl_stmt(shader, func, names, s, "  ", out)
  }
}

///|
/// Translate a validated `@moonnaga.Module` into MSL using explicit options.
pub fn write_module_with(
  shader : @moonnaga.Module,
  _info : @valid.ModuleInfo,
  options : MslOptions,
) -> String {
  let out : Array[String] = [
    "// MSL " + options.version,
    "#include <metal_stdlib>",
    "using namespace metal;",
    "",
  ]
  for i = 0; i < shader.types.len(); i = i + 1 {
    let ty = shader.types.get(@moonnaga.Handle::new(i))
    match (ty.name, ty.inner) {
      (Some(name), Struct(st)) =>
        msl_struct_decl(shader, name, st, options.pack_vec3, out)
      _ => ()
    }
  }
  let has_arg_buf = if options.argument_buffers {
    msl_emit_arg_buffer(shader, options, out)
  } else {
    false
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
          Some(ty) => msl_type(shader, ty)
          None => "void"
        }
        let params : Array[String] = []
        for j = 0; j < f.arguments.length(); j = j + 1 {
          let arg = f.arguments[j]
          let aname = arg.name.unwrap_or("arg" + j.to_string())
          params.push(msl_type(shader, arg.ty) + " " + aname)
        }
        out.push(ret + " " + fname + "(" + params.join(", ") + ") {")
        msl_emit_func_body(shader, f, options, out)
        out.push("}")
        out.push("")
      }
    }
  }
  for ep in shader.entry_points {
    let qual = match ep.stage {
      Vertex => "vertex"
      Fragment => "fragment"
      _ => "kernel"
    }
    let ep_func = shader.functions.get(ep.function)
    let ret = match ep_func.result.ty {
      Some(ty) => msl_type(shader, ty)
      None => "void"
    }
    let params : Array[String] = []
    if has_arg_buf {
      params.push(
        "constant ArgumentBuffer& args [[buffer(" +
        options.argument_buffer_index.to_string() +
        ")]]",
      )
    } else {
      for i = 0; i < shader.global_variables.len(); i = i + 1 {
        let g = shader.global_variables.get(@moonnaga.Handle::new(i))
        match msl_param_for_global(shader, g, i, options) {
          Some(p) => params.push(p)
          None => ()
        }
      }
    }
    for i = 0; i < ep_func.arguments.length(); i = i + 1 {
      let arg = ep_func.arguments[i]
      let aname = arg.name.unwrap_or("arg" + i.to_string())
      let attr = msl_binding_attr(arg.binding, false)
      params.push(msl_type(shader, arg.ty) + " " + aname + attr)
    }
    out.push(qual + " " + ret + " " + ep.name + "(" + params.join(", ") + ") {")
    for i = 0; i < shader.global_variables.len(); i = i + 1 {
      let g = shader.global_variables.get(@moonnaga.Handle::new(i))
      if g.space == @moonnaga.WorkGroup {
        let gname = g.name.unwrap_or("g" + i.to_string())
        out.push("  threadgroup " + msl_type(shader, g.ty) + " " + gname + ";")
      }
    }
    msl_emit_func_body(shader, ep_func, options, out)
    out.push("}")
  }
  out.join("\n") + "\n"
}

///|
/// Translate a validated `@moonnaga.Module` into Metal Shading Language (MSL) source.
pub fn write_module(
  shader : @moonnaga.Module,
  info : @valid.ModuleInfo,
) -> String {
  write_module_with(shader, info, MslOptions::default())
}
