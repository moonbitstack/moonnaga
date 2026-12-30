// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
fn msl_literal(lit : @moonnaga.Literal) -> String {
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
}

///|
fn msl_swizzle_char(c : @moonnaga.SwizzleComponent) -> String {
  match c {
    X => "x"
    Y => "y"
    Z => "z"
    W => "w"
  }
}

///|
fn msl_member_suffix(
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
fn msl_binary_op(op : @moonnaga.BinaryOperator) -> String {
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
fn msl_math(fun : @moonnaga.MathFunction, args : Array[String]) -> String {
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
    Ceil => "ceil"
    Floor => "floor"
    Round => "rint"
    Fract => "fract"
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
    Fma => "fma"
    Mix => "mix"
    Step => "step"
    SmoothStep => "smoothstep"
    Sqrt => "sqrt"
    InverseSqrt => "rsqrt"
    Transpose => "transpose"
    Determinant => "determinant"
    CountTrailingZeros => "ctz"
    CountLeadingZeros => "clz"
    CountOneBits => "popcount"
    ReverseBits => "reverse_bits"
    Radians => return "(" + joined + " * 0.017453292519943295f)"
    Degrees => return "(" + joined + " * 57.29577951308232f)"
    Pack4x8snorm => "pack_float_to_snorm4x8"
    Pack4x8unorm => "pack_float_to_unorm4x8"
    Pack2x16snorm => "pack_float_to_snorm2x16"
    Pack2x16unorm => "pack_float_to_unorm2x16"
    Unpack4x8snorm => "unpack_snorm4x8_to_float"
    Unpack4x8unorm => "unpack_unorm4x8_to_float"
    Unpack2x16snorm => "unpack_snorm2x16_to_float"
    Unpack2x16unorm => "unpack_unorm2x16_to_float"
    _ => return "/* math */(" + joined + ")"
  }
  name + "(" + joined + ")"
}

///|
fn msl_subgroup(
  op : @moonnaga.SubgroupOperation,
  a : String,
  b : String,
) -> String {
  match op {
    Add => "simd_sum(" + a + ")"
    Mul => "simd_product(" + a + ")"
    Min => "simd_min(" + a + ")"
    Max => "simd_max(" + a + ")"
    And => "simd_and(" + a + ")"
    Or => "simd_or(" + a + ")"
    Xor => "simd_xor(" + a + ")"
    ExclusiveAdd => "simd_prefix_exclusive_sum(" + a + ")"
    InclusiveAdd => "simd_prefix_inclusive_sum(" + a + ")"
    ExclusiveMul => "simd_prefix_exclusive_product(" + a + ")"
    InclusiveMul => "simd_prefix_inclusive_product(" + a + ")"
    Broadcast => "simd_broadcast(" + a + ", " + b + ")"
    BroadcastFirst => "simd_broadcast_first(" + a + ")"
    Shuffle => "simd_shuffle(" + a + ", " + b + ")"
    ShuffleXor => "simd_shuffle_xor(" + a + ", " + b + ")"
    ShuffleUp => "simd_shuffle_up(" + a + ", " + b + ")"
    ShuffleDown => "simd_shuffle_down(" + a + ", " + b + ")"
    Ballot => "uint4(simd_ballot(" + a + "), 0u, 0u, 0u)"
    SubgroupAll => "simd_all(" + a + ")"
    SubgroupAny => "simd_any(" + a + ")"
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
    Literal(lit) => msl_literal(lit)
    Constant(c) =>
      shader.constants.get(c).name.unwrap_or("c" + c.to_int().to_string())
    Override(o) => shader.overrides.get(o).name
    ZeroValue(ty) => msl_type(shader, ty) + "(0)"
    Compose(c) => {
      let args = c.components.map(fn(h) { msl_expr(shader, func, names, h) })
      msl_type(shader, c.ty) + "(" + args.join(", ") + ")"
    }
    Splat(s) =>
      "splat" +
      s.size.to_int().to_string() +
      "(" +
      msl_expr(shader, func, names, s.value) +
      ")"
    Swizzle(s) => {
      let pat = s.pattern.map(msl_swizzle_char).join("")
      msl_expr(shader, func, names, s.vector) + "." + pat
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
    AccessIndex(a) =>
      msl_expr(shader, func, names, a.base) +
      msl_member_suffix(shader, func, a.base, a.index)
    Unary(u) => {
      let op = match u.op {
        Negate => "-"
        LogicalNot => "!"
        BitwiseNot => "~"
      }
      "(" + op + msl_expr(shader, func, names, u.expr) + ")"
    }
    Binary(b) =>
      "(" +
      msl_expr(shader, func, names, b.left) +
      " " +
      msl_binary_op(b.op) +
      " " +
      msl_expr(shader, func, names, b.right) +
      ")"
    Select(s) =>
      "select(" +
      msl_expr(shader, func, names, s.reject) +
      ", " +
      msl_expr(shader, func, names, s.accept) +
      ", " +
      msl_expr(shader, func, names, s.condition) +
      ")"
    Derivative(d) => {
      let fn_name = match d.axis {
        X => "dfdx"
        Y => "dfdy"
        Width => "fwidth"
      }
      fn_name + "(" + msl_expr(shader, func, names, d.expr) + ")"
    }
    Relational(r) => {
      let fn_name = match r.fun {
        All => "all"
        Any => "any"
        IsNan => "isnan"
        IsInf => "isinf"
      }
      fn_name + "(" + msl_expr(shader, func, names, r.argument) + ")"
    }
    Math(m) => {
      let args : Array[String] = [msl_expr(shader, func, names, m.arg)]
      match m.arg1 {
        Some(h) => args.push(msl_expr(shader, func, names, h))
        None => ()
      }
      match m.arg2 {
        Some(h) => args.push(msl_expr(shader, func, names, h))
        None => ()
      }
      match m.arg3 {
        Some(h) => args.push(msl_expr(shader, func, names, h))
        None => ()
      }
      msl_math(m.fun, args)
    }
    As(a) => {
      let dst = match a.convert {
        Some(w) => msl_scalar(@moonnaga.Scalar::new(a.kind, w))
        None =>
          return "as_type<" +
            msl_scalar(@moonnaga.Scalar::new(a.kind, 4)) +
            ">(" +
            msl_expr(shader, func, names, a.expr) +
            ")"
      }
      "static_cast<" + dst + ">(" + msl_expr(shader, func, names, a.expr) + ")"
    }
    ImageSample(s) => {
      let img = msl_expr(shader, func, names, s.image)
      let samp = msl_expr(shader, func, names, s.sampler)
      let coord = msl_expr(shader, func, names, s.coordinate)
      let args : Array[String] = [samp, coord]
      match s.array_index {
        Some(ai) => args.push(msl_expr(shader, func, names, ai))
        None => ()
      }
      match s.depth_ref {
        Some(dr) => args.push(msl_expr(shader, func, names, dr))
        None => ()
      }
      match s.level {
        Auto => ()
        Zero => args.push("level(0.0f)")
        Exact(l) => args.push("level(" + msl_expr(shader, func, names, l) + ")")
        Bias(b) => args.push("bias(" + msl_expr(shader, func, names, b) + ")")
        Gradient(dx, dy) =>
          args.push(
            "gradient2d(" +
            msl_expr(shader, func, names, dx) +
            ", " +
            msl_expr(shader, func, names, dy) +
            ")",
          )
      }
      match s.offset {
        Some(off) => args.push(msl_expr(shader, func, names, off))
        None => ()
      }
      let fn_name = match (s.depth_ref, s.gather) {
        (Some(_), _) => "sample_compare"
        (None, Some(comp)) =>
          return img +
            ".gather(" +
            args.join(", ") +
            ", component::" +
            msl_swizzle_char(comp) +
            ")"
        _ => "sample"
      }
      img + "." + fn_name + "(" + args.join(", ") + ")"
    }
    ImageLoad(l) => {
      let img = msl_expr(shader, func, names, l.image)
      let coord = msl_expr(shader, func, names, l.coordinate)
      let args : Array[String] = ["uint2(" + coord + ")"]
      match l.array_index {
        Some(ai) => args.push(msl_expr(shader, func, names, ai))
        None => ()
      }
      match l.level {
        Some(lv) => args.push(msl_expr(shader, func, names, lv))
        None => ()
      }
      img + ".read(" + args.join(", ") + ")"
    }
    ImageQuery(q) => {
      let img = msl_expr(shader, func, names, q.image)
      match q.query {
        Size => "uint2(" + img + ".get_width(), " + img + ".get_height())"
        NumLevels => img + ".get_num_mip_levels()"
        NumLayers => img + ".get_array_size()"
        NumSamples => img + ".get_num_samples()"
      }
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
      msl_subgroup(sg.op, a, b)
    }
    CallResult(h)
    | AtomicResult({ ty: h, .. })
    | WorkGroupUniformLoadResult(h) =>
      names.get(h.to_int()).unwrap_or("_tmp" + handle.to_int().to_string())
    ArrayLength(h) =>
      "/* length */sizeof(" + msl_expr(shader, func, names, h) + ")"
  }
}
