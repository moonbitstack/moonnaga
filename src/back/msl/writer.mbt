// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
fn msl_scalar(s : @moonnaga.Scalar) -> String {
  match s.kind {
    Float =>
      if s.width == 2 {
        "half"
      } else if s.width == 8 {
        "double"
      } else {
        "float"
      }
    Sint => if s.width == 8 { "long" } else { "int" }
    Uint => if s.width == 8 { "ulong" } else { "uint" }
    Bool | AbstractInt | AbstractFloat =>
      if s.kind == Bool {
        "bool"
      } else if s.kind == AbstractInt {
        "int"
      } else {
        "float"
      }
  }
}

///|
fn msl_type(shader : @moonnaga.Module, handle : @moonnaga.Handle) -> String {
  let ty = shader.types.get(handle)
  match ty.name {
    Some(name) => return name
    None => ()
  }
  match ty.inner {
    Scalar(s) => msl_scalar(s)
    Vector(v) => msl_scalar(v.scalar) + v.size.to_int().to_string()
    Matrix(m) =>
      msl_scalar(m.scalar) +
      m.columns.to_int().to_string() +
      "x" +
      m.rows.to_int().to_string()
    Array(a) =>
      match a.size {
        Fixed(n) =>
          "array<" + msl_type(shader, a.base) + ", " + n.to_string() + ">"
        _ => msl_type(shader, a.base) + "*"
      }
    Pointer(p) => msl_type(shader, p.base) + "*"
    _ => "void"
  }
}

///|
fn msl_expr(
  shader : @moonnaga.Module,
  func : @moonnaga.Function,
  names : Map[Int32, String],
  handle : @moonnaga.Handle,
) -> String {
  match names.get(handle.to_int()) {
    Some(n) => return n
    None => ()
  }
  match func.expressions.get(handle) {
    Literal(lit) =>
      match lit {
        F16(v) => "half(" + v.to_f32().to_string() + ")"
        F32(v) => v.to_string() + "f"
        F64(v) => v.to_string()
        I32(v) => v.to_string()
        U32(v) => v.to_string() + "u"
        I64(v) => v.to_string() + "L"
        U64(v) => v.to_string() + "UL"
        Bool(b) => if b { "true" } else { "false" }
        AbstractInt(v) => v.to_string()
        AbstractFloat(v) => v.to_string()
      }
    FunctionArgument(i) =>
      func.arguments[i].name.unwrap_or("arg" + i.to_string())
    GlobalVariable(g) =>
      shader.global_variables.get(g).name.unwrap_or(
        "g" + g.to_int().to_string(),
      )
    LocalVariable(l) =>
      func.local_variables.get(l).name.unwrap_or("v" + l.to_int().to_string())
    Load(ptr) => msl_expr(shader, func, names, ptr)
    Access(a) =>
      msl_expr(shader, func, names, a.base) +
      "[" +
      msl_expr(shader, func, names, a.index) +
      "]"
    AccessIndex(a) => {
      let base = msl_expr(shader, func, names, a.base)
      let suf = match a.index {
        0 => ".x"
        1 => ".y"
        2 => ".z"
        _ => "[" + a.index.to_string() + "]"
      }
      base + suf
    }
    Binary(b) => {
      let op = match b.op {
        Add => "+"
        Subtract => "-"
        Multiply => "*"
        Divide => "/"
        Modulo => "%"
        Equal => "=="
        NotEqual => "!="
        Less => "<"
        LessEqual => "<="
        Greater => ">"
        GreaterEqual => ">="
        And => "&"
        ExclusiveOr => "^"
        InclusiveOr => "|"
        LogicalAnd => "&&"
        LogicalOr => "||"
        ShiftLeft => "<<"
        ShiftRight => ">>"
      }
      "(" +
      msl_expr(shader, func, names, b.left) +
      " " +
      op +
      " " +
      msl_expr(shader, func, names, b.right) +
      ")"
    }
    Subgroup(sg) => {
      let a = match sg.arg {
        Some(h) => msl_expr(shader, func, names, h)
        None => ""
      }
      let b = match sg.arg2 {
        Some(h) => msl_expr(shader, func, names, h)
        None => ""
      }
      match sg.op {
        Add => "simd_sum(" + a + ")"
        Mul => "simd_product(" + a + ")"
        Min => "simd_min(" + a + ")"
        Max => "simd_max(" + a + ")"
        And => "simd_and(" + a + ")"
        Or => "simd_or(" + a + ")"
        Xor => "simd_xor(" + a + ")"
        ExclusiveAdd => "simd_prefix_exclusive_sum(" + a + ")"
        InclusiveAdd => "simd_prefix_inclusive_sum(" + a + ")"
        Broadcast => "simd_broadcast(" + a + ", " + b + ")"
        BroadcastFirst => "simd_broadcast_first(" + a + ")"
        Shuffle => "simd_shuffle(" + a + ", " + b + ")"
        ShuffleXor => "simd_shuffle_xor(" + a + ", " + b + ")"
        ShuffleUp => "simd_shuffle_up(" + a + ", " + b + ")"
        ShuffleDown => "simd_shuffle_down(" + a + ", " + b + ")"
        SubgroupAll => "simd_all(" + a + ")"
        SubgroupAny => "simd_any(" + a + ")"
        _ => "simd_sum(" + a + ")"
      }
    }
    _ => "0"
  }
}

///|
fn msl_stmt(
  shader : @moonnaga.Module,
  func : @moonnaga.Function,
  names : Map[Int32, String],
  stmt : @moonnaga.Statement,
  indent : String,
  out : Array[String],
) -> Unit {
  match stmt {
    Emit(_) => ()
    Store(s) =>
      out.push(
        indent +
        msl_expr(shader, func, names, s.pointer) +
        " = " +
        msl_expr(shader, func, names, s.value) +
        ";",
      )
    ControlBarrier(kind) =>
      if kind == @moonnaga.Subgroup {
        out.push(indent + "simdgroup_barrier(mem_flags::mem_threadgroup);")
      } else {
        out.push(indent + "threadgroup_barrier(mem_flags::mem_threadgroup);")
      }
    If(iff) => {
      out.push(
        indent + "if (" + msl_expr(shader, func, names, iff.condition) + ") {",
      )
      for s in iff.accept {
        msl_stmt(shader, func, names, s, indent + "  ", out)
      }
      if !iff.reject.is_empty() {
        out.push(indent + "} else {")
        for s in iff.reject {
          msl_stmt(shader, func, names, s, indent + "  ", out)
        }
      }
      out.push(indent + "}")
    }
    Return(v) =>
      match v {
        Some(h) =>
          out.push(indent + "return " + msl_expr(shader, func, names, h) + ";")
        None => out.push(indent + "return;")
      }
    _ => ()
  }
}

///|
/// Translate a validated `@moonnaga.Module` into Metal Shading Language (MSL) source.
pub fn write_module(
  shader : @moonnaga.Module,
  _info : @valid.ModuleInfo,
) -> String {
  let out : Array[String] = [
    "#include <metal_stdlib>", "using namespace metal;", "",
  ]
  for i = 0; i < shader.types.len(); i = i + 1 {
    let ty = shader.types.get(@moonnaga.Handle::new(i))
    match (ty.name, ty.inner) {
      (Some(name), Struct(st)) => {
        out.push("struct " + name + " {")
        for m in st.members {
          out.push("  " + msl_type(shader, m.ty) + " " + m.name + ";")
        }
        out.push("};")
        out.push("")
      }
      _ => ()
    }
  }
  for ep in shader.entry_points {
    let qual = match ep.stage {
      Vertex => "vertex"
      Fragment => "fragment"
      _ => "kernel"
    }
    let params : Array[String] = []
    for i = 0; i < shader.global_variables.len(); i = i + 1 {
      let g = shader.global_variables.get(@moonnaga.Handle::new(i))
      let gname = g.name.unwrap_or("g" + i.to_string())
      match (g.space, g.binding) {
        (Storage(Read), Some(b)) =>
          params.push(
            "const device " +
            msl_type(shader, g.ty) +
            " " +
            gname +
            " [[buffer(" +
            b.binding.to_string() +
            ")]]",
          )
        (Storage(_), Some(b)) =>
          params.push(
            "device " +
            msl_type(shader, g.ty) +
            " " +
            gname +
            " [[buffer(" +
            b.binding.to_string() +
            ")]]",
          )
        (Uniform, Some(b)) =>
          params.push(
            "constant " +
            msl_type(shader, g.ty) +
            "& " +
            gname +
            " [[buffer(" +
            b.binding.to_string() +
            ")]]",
          )
        _ => ()
      }
    }
    let ep_func = shader.functions.get(ep.function)
    for i = 0; i < ep_func.arguments.length(); i = i + 1 {
      let arg = ep_func.arguments[i]
      let aname = arg.name.unwrap_or("arg" + i.to_string())
      let attr = match arg.binding {
        Some(BuiltIn(GlobalInvocationId)) => " [[thread_position_in_grid]]"
        Some(BuiltIn(LocalInvocationId)) =>
          " [[thread_position_in_threadgroup]]"
        Some(BuiltIn(WorkgroupId)) => " [[threadgroup_position_in_grid]]"
        Some(BuiltIn(LocalInvocationIndex)) =>
          " [[thread_index_in_threadgroup]]"
        Some(BuiltIn(SubgroupInvocationId)) => " [[thread_index_in_simdgroup]]"
        _ => ""
      }
      params.push(msl_type(shader, arg.ty) + " " + aname + attr)
    }
    out.push(qual + " void " + ep.name + "(" + params.join(", ") + ") {")
    let names : Map[Int32, String] = Map([])
    for s in ep_func.body {
      msl_stmt(shader, ep_func, names, s, "  ", out)
    }
    out.push("}")
  }
  out.join("\n") + "\n"
}
