// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
fn hlsl_scalar(s : @moonnaga.Scalar) -> String {
  match s.kind {
    Float =>
      if s.width == 2 {
        "float16_t"
      } else if s.width == 8 {
        "double"
      } else {
        "float"
      }
    Sint => if s.width == 8 { "int64_t" } else { "int" }
    Uint => if s.width == 8 { "uint64_t" } else { "uint" }
    Bool => "bool"
    AbstractInt => "int"
    AbstractFloat => "float"
  }
}

///|
fn hlsl_type(shader : @moonnaga.Module, handle : @moonnaga.Handle) -> String {
  let ty = shader.types.get(handle)
  match ty.name {
    Some(name) => return name
    None => ()
  }
  match ty.inner {
    Scalar(s) => hlsl_scalar(s)
    Vector(v) => hlsl_scalar(v.scalar) + v.size.to_int().to_string()
    Matrix(m) =>
      hlsl_scalar(m.scalar) +
      m.rows.to_int().to_string() +
      "x" +
      m.columns.to_int().to_string()
    Array(a) => hlsl_type(shader, a.base)
    Pointer(p) => hlsl_type(shader, p.base)
    _ => "void"
  }
}

///|
fn hlsl_expr(
  shader : @moonnaga.Module,
  func : @moonnaga.Function,
  handle : @moonnaga.Handle,
) -> String {
  match func.expressions.get(handle) {
    Literal(lit) =>
      match lit {
        F16(v) => "float16_t(" + v.to_f32().to_string() + ")"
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
    Load(ptr) => hlsl_expr(shader, func, ptr)
    Access(a) =>
      hlsl_expr(shader, func, a.base) +
      "[" +
      hlsl_expr(shader, func, a.index) +
      "]"
    AccessIndex(a) => {
      let base = hlsl_expr(shader, func, a.base)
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
      hlsl_expr(shader, func, b.left) +
      " " +
      op +
      " " +
      hlsl_expr(shader, func, b.right) +
      ")"
    }
    Subgroup(sg) => {
      let a = match sg.arg {
        Some(h) => hlsl_expr(shader, func, h)
        None => ""
      }
      let b = match sg.arg2 {
        Some(h) => hlsl_expr(shader, func, h)
        None => ""
      }
      match sg.op {
        Add => "WaveActiveSum(" + a + ")"
        Mul => "WaveActiveProduct(" + a + ")"
        Min => "WaveActiveMin(" + a + ")"
        Max => "WaveActiveMax(" + a + ")"
        And => "WaveActiveBitAnd(" + a + ")"
        Or => "WaveActiveBitOr(" + a + ")"
        Xor => "WaveActiveBitXor(" + a + ")"
        ExclusiveAdd => "WavePrefixSum(" + a + ")"
        ExclusiveMul => "WavePrefixProduct(" + a + ")"
        Broadcast | Shuffle | ShuffleXor =>
          "WaveReadLaneAt(" + a + ", " + b + ")"
        BroadcastFirst => "WaveReadLaneFirst(" + a + ")"
        Ballot => "WaveActiveBallot(" + a + ")"
        SubgroupAll => "WaveActiveAllTrue(" + a + ")"
        SubgroupAny => "WaveActiveAnyTrue(" + a + ")"
        _ => "WaveActiveSum(" + a + ")"
      }
    }
    _ => "0"
  }
}

///|
fn hlsl_stmt(
  shader : @moonnaga.Module,
  func : @moonnaga.Function,
  stmt : @moonnaga.Statement,
  indent : String,
  out : Array[String],
) -> Unit {
  match stmt {
    Emit(_) => ()
    Store(s) =>
      out.push(
        indent +
        hlsl_expr(shader, func, s.pointer) +
        " = " +
        hlsl_expr(shader, func, s.value) +
        ";",
      )
    ControlBarrier(_) => out.push(indent + "GroupMemoryBarrierWithGroupSync();")
    If(iff) => {
      out.push(indent + "if (" + hlsl_expr(shader, func, iff.condition) + ") {")
      for s in iff.accept {
        hlsl_stmt(shader, func, s, indent + "  ", out)
      }
      if !iff.reject.is_empty() {
        out.push(indent + "} else {")
        for s in iff.reject {
          hlsl_stmt(shader, func, s, indent + "  ", out)
        }
      }
      out.push(indent + "}")
    }
    Return(v) =>
      match v {
        Some(h) =>
          out.push(indent + "return " + hlsl_expr(shader, func, h) + ";")
        None => out.push(indent + "return;")
      }
    _ => ()
  }
}

///|
/// Translate a validated `@moonnaga.Module` into HLSL SM 6.0+ source.
pub fn write_module(
  shader : @moonnaga.Module,
  _info : @valid.ModuleInfo,
) -> String {
  let out : Array[String] = []
  for i = 0; i < shader.global_variables.len(); i = i + 1 {
    let g = shader.global_variables.get(@moonnaga.Handle::new(i))
    let gname = g.name.unwrap_or("g" + i.to_string())
    match (g.space, g.binding) {
      (Storage(Read), Some(b)) =>
        out.push(
          "StructuredBuffer<" +
          hlsl_type(shader, g.ty) +
          "> " +
          gname +
          " : register(t" +
          b.binding.to_string() +
          ", space" +
          b.group.to_string() +
          ");",
        )
      (Storage(_), Some(b)) =>
        out.push(
          "RWStructuredBuffer<" +
          hlsl_type(shader, g.ty) +
          "> " +
          gname +
          " : register(u" +
          b.binding.to_string() +
          ", space" +
          b.group.to_string() +
          ");",
        )
      (Uniform, Some(b)) =>
        out.push(
          "ConstantBuffer<" +
          hlsl_type(shader, g.ty) +
          "> " +
          gname +
          " : register(b" +
          b.binding.to_string() +
          ", space" +
          b.group.to_string() +
          ");",
        )
      _ => ()
    }
  }
  if !out.is_empty() {
    out.push("")
  }
  for ep in shader.entry_points {
    if ep.stage == @moonnaga.Compute {
      let wx = ep.workgroup_size[0]
      let wy = ep.workgroup_size[1]
      let wz = ep.workgroup_size[2]
      out.push("[numthreads(\{wx}, \{wy}, \{wz})]")
    }
    let ep_func = shader.functions.get(ep.function)
    let params : Array[String] = []
    for i = 0; i < ep_func.arguments.length(); i = i + 1 {
      let arg = ep_func.arguments[i]
      let aname = arg.name.unwrap_or("arg" + i.to_string())
      let sem = match arg.binding {
        Some(BuiltIn(GlobalInvocationId)) => " : SV_DispatchThreadID"
        Some(BuiltIn(LocalInvocationId)) => " : SV_GroupThreadID"
        Some(BuiltIn(WorkgroupId)) => " : SV_GroupID"
        Some(BuiltIn(LocalInvocationIndex)) => " : SV_GroupIndex"
        _ => ""
      }
      params.push(hlsl_type(shader, arg.ty) + " " + aname + sem)
    }
    out.push("void " + ep.name + "(" + params.join(", ") + ") {")
    for s in ep_func.body {
      hlsl_stmt(shader, ep_func, s, "  ", out)
    }
    out.push("}")
  }
  out.join("\n") + "\n"
}
