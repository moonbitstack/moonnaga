// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
fn glsl_scalar(s : @moonnaga.Scalar) -> String {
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
fn glsl_vec_prefix(s : @moonnaga.Scalar) -> String {
  match s.kind {
    Float => if s.width == 2 { "f16" } else if s.width == 8 { "d" } else { "" }
    Sint => "i"
    Uint => "u"
    Bool => "b"
    AbstractInt => "i"
    AbstractFloat => ""
  }
}

///|
fn glsl_type(shader : @moonnaga.Module, handle : @moonnaga.Handle) -> String {
  let ty = shader.types.get(handle)
  match ty.name {
    Some(name) => return name
    None => ()
  }
  match ty.inner {
    Scalar(s) => glsl_scalar(s)
    Vector(v) => glsl_vec_prefix(v.scalar) + "vec" + v.size.to_int().to_string()
    Matrix(m) =>
      if m.scalar.width == 8 {
        "dmat" +
        m.columns.to_int().to_string() +
        "x" +
        m.rows.to_int().to_string()
      } else {
        "mat" +
        m.columns.to_int().to_string() +
        "x" +
        m.rows.to_int().to_string()
      }
    Array(a) =>
      match a.size {
        Fixed(n) => glsl_type(shader, a.base) + "[" + n.to_string() + "]"
        _ => glsl_type(shader, a.base) + "[]"
      }
    Pointer(p) => glsl_type(shader, p.base)
    _ => "void"
  }
}

///|
fn glsl_expr(
  shader : @moonnaga.Module,
  func : @moonnaga.Function,
  handle : @moonnaga.Handle,
) -> String {
  match func.expressions.get(handle) {
    Literal(lit) =>
      match lit {
        F16(v) => "float16_t(" + v.to_f32().to_string() + ")"
        F32(v) => v.to_string()
        F64(v) => v.to_string() + "lf"
        I32(v) => v.to_string()
        U32(v) => v.to_string() + "u"
        I64(v) => v.to_string()
        U64(v) => v.to_string() + "ul"
        Bool(b) => if b { "true" } else { "false" }
        AbstractInt(v) => v.to_string()
        AbstractFloat(v) => v.to_string()
      }
    FunctionArgument(i) =>
      match func.arguments[i].binding {
        Some(BuiltIn(GlobalInvocationId)) => "gl_GlobalInvocationID"
        Some(BuiltIn(LocalInvocationId)) => "gl_LocalInvocationID"
        Some(BuiltIn(WorkgroupId)) => "gl_WorkGroupID"
        Some(BuiltIn(LocalInvocationIndex)) => "gl_LocalInvocationIndex"
        Some(BuiltIn(SubgroupInvocationId)) => "gl_SubgroupInvocationID"
        Some(BuiltIn(SubgroupSize)) => "gl_SubgroupSize"
        _ => func.arguments[i].name.unwrap_or("arg" + i.to_string())
      }
    GlobalVariable(g) =>
      shader.global_variables.get(g).name.unwrap_or(
        "g" + g.to_int().to_string(),
      ) +
      "_data"
    LocalVariable(l) =>
      func.local_variables.get(l).name.unwrap_or("v" + l.to_int().to_string())
    Load(ptr) => glsl_expr(shader, func, ptr)
    Access(a) =>
      glsl_expr(shader, func, a.base) +
      "[" +
      glsl_expr(shader, func, a.index) +
      "]"
    AccessIndex(a) => {
      let base = glsl_expr(shader, func, a.base)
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
      glsl_expr(shader, func, b.left) +
      " " +
      op +
      " " +
      glsl_expr(shader, func, b.right) +
      ")"
    }
    Subgroup(sg) => {
      let a = match sg.arg {
        Some(h) => glsl_expr(shader, func, h)
        None => ""
      }
      let b = match sg.arg2 {
        Some(h) => glsl_expr(shader, func, h)
        None => ""
      }
      match sg.op {
        Add => "subgroupAdd(" + a + ")"
        Mul => "subgroupMul(" + a + ")"
        Min => "subgroupMin(" + a + ")"
        Max => "subgroupMax(" + a + ")"
        And => "subgroupAnd(" + a + ")"
        Or => "subgroupOr(" + a + ")"
        Xor => "subgroupXor(" + a + ")"
        ExclusiveAdd => "subgroupExclusiveAdd(" + a + ")"
        ExclusiveMul => "subgroupExclusiveMul(" + a + ")"
        InclusiveAdd => "subgroupInclusiveAdd(" + a + ")"
        InclusiveMul => "subgroupInclusiveMul(" + a + ")"
        Broadcast => "subgroupBroadcast(" + a + ", " + b + ")"
        BroadcastFirst => "subgroupBroadcastFirst(" + a + ")"
        Shuffle => "subgroupShuffle(" + a + ", " + b + ")"
        ShuffleXor => "subgroupShuffleXor(" + a + ", " + b + ")"
        ShuffleUp => "subgroupShuffleUp(" + a + ", " + b + ")"
        ShuffleDown => "subgroupShuffleDown(" + a + ", " + b + ")"
        Ballot => "subgroupBallot(" + a + ")"
        SubgroupAll => "subgroupAll(" + a + ")"
        SubgroupAny => "subgroupAny(" + a + ")"
      }
    }
    _ => "0"
  }
}

///|
fn glsl_stmt(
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
        glsl_expr(shader, func, s.pointer) +
        " = " +
        glsl_expr(shader, func, s.value) +
        ";",
      )
    ControlBarrier(kind) =>
      if kind == @moonnaga.Subgroup {
        out.push(indent + "subgroupBarrier();")
      } else {
        out.push(indent + "barrier();")
      }
    If(iff) => {
      out.push(indent + "if (" + glsl_expr(shader, func, iff.condition) + ") {")
      for s in iff.accept {
        glsl_stmt(shader, func, s, indent + "  ", out)
      }
      if !iff.reject.is_empty() {
        out.push(indent + "} else {")
        for s in iff.reject {
          glsl_stmt(shader, func, s, indent + "  ", out)
        }
      }
      out.push(indent + "}")
    }
    Return(v) =>
      match v {
        Some(h) =>
          out.push(indent + "return " + glsl_expr(shader, func, h) + ";")
        None => out.push(indent + "return;")
      }
    _ => ()
  }
}

///|
/// Translate a validated `@moonnaga.Module` into Vulkan GLSL 450 source.
pub fn write_module(
  shader : @moonnaga.Module,
  _info : @valid.ModuleInfo,
) -> String {
  let mut uses_f16 = false
  let mut uses_subgroups = false
  for i = 0; i < shader.types.len(); i = i + 1 {
    match shader.scalar_of(@moonnaga.Handle::new(i)) {
      Some(s) if s.kind == @moonnaga.Float && s.width == 2 => uses_f16 = true
      _ => ()
    }
  }
  for f in shader.functions {
    for e in f.expressions {
      if e is @moonnaga.Subgroup(_) {
        uses_subgroups = true
      }
    }
    for s in f.body {
      if s is @moonnaga.ControlBarrier(@moonnaga.BarrierKind::Subgroup) {
        uses_subgroups = true
      }
    }
  }
  for ep in shader.entry_points {
    let ep_func = shader.functions.get(ep.function)
    for e in ep_func.expressions {
      if e is @moonnaga.Expression::Subgroup(_) {
        uses_subgroups = true
      }
    }
    for s in ep_func.body {
      if s is @moonnaga.ControlBarrier(@moonnaga.BarrierKind::Subgroup) {
        uses_subgroups = true
      }
    }
  }
  let out : Array[String] = ["#version 450 core"]
  if uses_f16 {
    out.push(
      "#extension GL_EXT_shader_explicit_arithmetic_types_float16 : require",
    )
    out.push("#extension GL_EXT_shader_16bit_storage : require")
  }
  if uses_subgroups {
    out.push("#extension GL_KHR_shader_subgroup_basic : require")
    out.push("#extension GL_KHR_shader_subgroup_arithmetic : require")
    out.push("#extension GL_KHR_shader_subgroup_ballot : require")
    out.push("#extension GL_KHR_shader_subgroup_shuffle : require")
    if uses_f16 {
      out.push(
        "#extension GL_EXT_shader_subgroup_extended_types_float16 : require",
      )
    }
  }
  out.push("")

  for i = 0; i < shader.global_variables.len(); i = i + 1 {
    let g = shader.global_variables.get(@moonnaga.Handle::new(i))
    let gname = g.name.unwrap_or("g" + i.to_string())
    match (g.space, g.binding) {
      (Storage(access), Some(b)) => {
        let ro = if access == @moonnaga.Read { "readonly " } else { "" }
        let field_decl = match shader.types.get(g.ty).inner {
          @moonnaga.Array({ base, size: Dynamic, .. }) =>
            glsl_type(shader, base) + " " + gname + "_data[];"
          _ => glsl_type(shader, g.ty) + " " + gname + "_data;"
        }
        out.push(
          "layout(set = \{b.group}, binding = \{b.binding}, std430) " +
          ro +
          "buffer " +
          gname +
          "_buf { " +
          field_decl +
          " };",
        )
      }
      (Uniform, Some(b)) =>
        out.push(
          "layout(set = \{b.group}, binding = \{b.binding}) uniform " +
          gname +
          "_ubo { " +
          glsl_type(shader, g.ty) +
          " " +
          gname +
          "_data; };",
        )
      _ => ()
    }
  }
  out.push("")
  for ep in shader.entry_points {
    if ep.stage == @moonnaga.Compute {
      let wx = ep.workgroup_size[0]
      let wy = ep.workgroup_size[1]
      let wz = ep.workgroup_size[2]
      out.push(
        "layout(local_size_x = \{wx}, local_size_y = \{wy}, local_size_z = \{wz}) in;",
      )
    }
    out.push("void main() {")
    let ep_func = shader.functions.get(ep.function)
    for s in ep_func.body {
      glsl_stmt(shader, ep_func, s, "  ", out)
    }
    out.push("}")
  }
  out.join("\n") + "\n"
}
