// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
fn hlsl_literal(lit : @moonnaga.Literal) -> String {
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
}

///|
fn hlsl_swizzle_char(c : @moonnaga.SwizzleComponent) -> String {
  match c {
    X => "x"
    Y => "y"
    Z => "z"
    W => "w"
  }
}

///|
fn hlsl_member_suffix(
  shader : @moonnaga.Module,
  func : @moonnaga.Function,
  base : @moonnaga.Handle,
  index : Int32,
) -> String {
  let bidx = base.to_int()
  if bidx >= 0 && bidx < func.expr_types.length() {
    let mut ty_h = func.expr_types[bidx]
    match shader.type_inner(ty_h) {
      Pointer(p) => ty_h = p.base
      _ => ()
    }
    match shader.type_inner(ty_h) {
      Struct(st) =>
        if index >= 0 && index < st.members.length() {
          return "." + st.members[index].name
        }
      Vector(_) =>
        return match index {
          0 => ".x"
          1 => ".y"
          2 => ".z"
          3 => ".w"
          _ => "[" + index.to_string() + "]"
        }
      _ => return "[" + index.to_string() + "]"
    }
  }
  match index {
    0 => ".x"
    1 => ".y"
    2 => ".z"
    3 => ".w"
    _ => "[" + index.to_string() + "]"
  }
}

///|
fn hlsl_binary_op(op : @moonnaga.BinaryOperator) -> String {
  match op {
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
}

///|
fn hlsl_math(fun : @moonnaga.MathFunction, args : Array[String]) -> String {
  let joined = args.join(", ")
  let name = match fun {
    Abs => "abs"
    Min => "min"
    Max => "max"
    Clamp => "clamp"
    Saturate => "saturate"
    Cos => "cos"
    Cosh => "cosh"
    Sin => "sin"
    Sinh => "sinh"
    Tan => "tan"
    Tanh => "tanh"
    Acos => "acos"
    Asin => "asin"
    Atan => "atan"
    Atan2 => "atan2"
    Asinh => "asinh"
    Acosh => "acosh"
    Atanh => "atanh"
    Radians => "radians"
    Degrees => "degrees"
    Ceil => "ceil"
    Floor => "floor"
    Round => "round"
    Fract => "frac"
    Trunc => "trunc"
    Exp => "exp"
    Exp2 => "exp2"
    Log => "log"
    Log2 => "log2"
    Pow => "pow"
    Dot => "dot"
    Cross => "cross"
    Distance => "distance"
    Length => "length"
    Normalize => "normalize"
    FaceForward => "faceforward"
    Reflect => "reflect"
    Refract => "refract"
    Sign => "sign"
    Fma => "mad"
    Mix => "lerp"
    Step => "step"
    SmoothStep => "smoothstep"
    Sqrt => "sqrt"
    InverseSqrt => "rsqrt"
    Transpose => "transpose"
    Determinant => "determinant"
    CountTrailingZeros => "firstbitlow"
    CountLeadingZeros => "firstbithigh"
    CountOneBits => "countbits"
    ReverseBits => "reversebits"
    _ => return "/* math */(" + joined + ")"
  }
  name + "(" + joined + ")"
}

///|
fn hlsl_subgroup(
  op : @moonnaga.SubgroupOperation,
  a : String,
  b : String,
) -> String {
  match op {
    Add => "WaveActiveSum(" + a + ")"
    Mul => "WaveActiveProduct(" + a + ")"
    Min => "WaveActiveMin(" + a + ")"
    Max => "WaveActiveMax(" + a + ")"
    And => "WaveActiveBitAnd(" + a + ")"
    Or => "WaveActiveBitOr(" + a + ")"
    Xor => "WaveActiveBitXor(" + a + ")"
    ExclusiveAdd => "WavePrefixSum(" + a + ")"
    ExclusiveMul => "WavePrefixProduct(" + a + ")"
    InclusiveAdd => "(WavePrefixSum(" + a + ") + " + a + ")"
    InclusiveMul => "(WavePrefixProduct(" + a + ") * " + a + ")"
    Broadcast | Shuffle | ShuffleXor => "WaveReadLaneAt(" + a + ", " + b + ")"
    BroadcastFirst => "WaveReadLaneFirst(" + a + ")"
    ShuffleUp => "WaveReadLaneAt(" + a + ", WaveGetLaneIndex() - " + b + ")"
    ShuffleDown => "WaveReadLaneAt(" + a + ", WaveGetLaneIndex() + " + b + ")"
    Ballot => "WaveActiveBallot(" + a + ")"
    SubgroupAll => "WaveActiveAllTrue(" + a + ")"
    SubgroupAny => "WaveActiveAnyTrue(" + a + ")"
  }
}

///|
fn hlsl_expr(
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
    Literal(lit) => hlsl_literal(lit)
    Constant(c) =>
      shader.constants.get(c).name.unwrap_or("c" + c.to_int().to_string())
    Override(o) => shader.overrides.get(o).name
    ZeroValue(ty) => "(" + hlsl_type(shader, ty) + ")0"
    Compose(c) => {
      let args = c.components.map(fn(h) { hlsl_expr(shader, func, names, h) })
      hlsl_type(shader, c.ty) + "(" + args.join(", ") + ")"
    }
    Splat(s) => "(" + hlsl_expr(shader, func, names, s.value) + ")"
    Swizzle(s) => {
      let pat = s.pattern.map(hlsl_swizzle_char).join("")
      hlsl_expr(shader, func, names, s.vector) + "." + pat
    }
    FunctionArgument(i) =>
      func.arguments[i].name.unwrap_or("arg" + i.to_string())
    GlobalVariable(g) =>
      shader.global_variables.get(g).name.unwrap_or(
        "g" + g.to_int().to_string(),
      )
    LocalVariable(l) =>
      func.local_variables.get(l).name.unwrap_or("v" + l.to_int().to_string())
    Load(ptr) => hlsl_expr(shader, func, names, ptr)
    Access(a) =>
      hlsl_expr(shader, func, names, a.base) +
      "[" +
      hlsl_expr(shader, func, names, a.index) +
      "]"
    AccessIndex(a) =>
      hlsl_expr(shader, func, names, a.base) +
      hlsl_member_suffix(shader, func, a.base, a.index)
    Unary(u) => {
      let op = match u.op {
        Negate => "-"
        LogicalNot => "!"
        BitwiseNot => "~"
      }
      "(" + op + hlsl_expr(shader, func, names, u.expr) + ")"
    }
    Binary(b) =>
      "(" +
      hlsl_expr(shader, func, names, b.left) +
      " " +
      hlsl_binary_op(b.op) +
      " " +
      hlsl_expr(shader, func, names, b.right) +
      ")"
    Select(s) =>
      "(" +
      hlsl_expr(shader, func, names, s.condition) +
      " ? " +
      hlsl_expr(shader, func, names, s.accept) +
      " : " +
      hlsl_expr(shader, func, names, s.reject) +
      ")"
    Derivative(d) => {
      let fn_name = match d.axis {
        X => "ddx"
        Y => "ddy"
        Width => "fwidth"
      }
      fn_name + "(" + hlsl_expr(shader, func, names, d.expr) + ")"
    }
    Relational(r) => {
      let fn_name = match r.fun {
        All => "all"
        Any => "any"
        IsNan => "isnan"
        IsInf => "isinf"
      }
      fn_name + "(" + hlsl_expr(shader, func, names, r.argument) + ")"
    }
    Math(m) => {
      let args : Array[String] = [hlsl_expr(shader, func, names, m.arg)]
      match m.arg1 {
        Some(h) => args.push(hlsl_expr(shader, func, names, h))
        None => ()
      }
      match m.arg2 {
        Some(h) => args.push(hlsl_expr(shader, func, names, h))
        None => ()
      }
      match m.arg3 {
        Some(h) => args.push(hlsl_expr(shader, func, names, h))
        None => ()
      }
      hlsl_math(m.fun, args)
    }
    As(a) => {
      let dst = match a.convert {
        Some(w) => hlsl_scalar(@moonnaga.Scalar::new(a.kind, w))
        None =>
          return match a.kind {
            Float => "asfloat(" + hlsl_expr(shader, func, names, a.expr) + ")"
            Sint => "asint(" + hlsl_expr(shader, func, names, a.expr) + ")"
            _ => "asuint(" + hlsl_expr(shader, func, names, a.expr) + ")"
          }
      }
      "((" + dst + ")(" + hlsl_expr(shader, func, names, a.expr) + "))"
    }
    ImageSample(s) => {
      let img = hlsl_expr(shader, func, names, s.image)
      let samp = hlsl_expr(shader, func, names, s.sampler)
      let coord = hlsl_expr(shader, func, names, s.coordinate)
      match (s.depth_ref, s.gather, s.level) {
        (Some(dr), _, _) =>
          img +
          ".SampleCmp(" +
          samp +
          ", " +
          coord +
          ", " +
          hlsl_expr(shader, func, names, dr) +
          ")"
        (None, Some(comp), _) => {
          let gfn = match comp {
            Y => "GatherGreen"
            Z => "GatherBlue"
            W => "GatherAlpha"
            _ => "GatherRed"
          }
          img + "." + gfn + "(" + samp + ", " + coord + ")"
        }
        (None, None, Zero) =>
          img + ".SampleLevel(" + samp + ", " + coord + ", 0.0f)"
        (None, None, Exact(l)) =>
          img +
          ".SampleLevel(" +
          samp +
          ", " +
          coord +
          ", " +
          hlsl_expr(shader, func, names, l) +
          ")"
        (None, None, Bias(b)) =>
          img +
          ".SampleBias(" +
          samp +
          ", " +
          coord +
          ", " +
          hlsl_expr(shader, func, names, b) +
          ")"
        (None, None, Gradient(dx, dy)) =>
          img +
          ".SampleGrad(" +
          samp +
          ", " +
          coord +
          ", " +
          hlsl_expr(shader, func, names, dx) +
          ", " +
          hlsl_expr(shader, func, names, dy) +
          ")"
        (None, None, Auto) => img + ".Sample(" + samp + ", " + coord + ")"
      }
    }
    ImageLoad(l) => {
      let img = hlsl_expr(shader, func, names, l.image)
      let coord = hlsl_expr(shader, func, names, l.coordinate)
      let lv = match l.level {
        Some(h) => hlsl_expr(shader, func, names, h)
        None => "0"
      }
      img + ".Load(int3(" + coord + ", " + lv + "))"
    }
    ImageQuery(q) => {
      let img = hlsl_expr(shader, func, names, q.image)
      match q.query {
        Size => img + ".GetDimensions()"
        NumLevels => img + ".GetDimensions()"
        NumLayers => img + ".GetDimensions()"
        NumSamples => img + ".GetDimensions()"
      }
    }
    Subgroup(sg) => {
      let a = match sg.arg {
        Some(h) => hlsl_expr(shader, func, names, h)
        None => ""
      }
      let b = match sg.arg2 {
        Some(h) => hlsl_expr(shader, func, names, h)
        None => ""
      }
      hlsl_subgroup(sg.op, a, b)
    }
    CallResult(h)
    | AtomicResult({ ty: h, .. })
    | WorkGroupUniformLoadResult(h) =>
      names.get(h.to_int()).unwrap_or("_tmp" + handle.to_int().to_string())
    ArrayLength(h) => "/* length */" + hlsl_expr(shader, func, names, h)
  }
}
