// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
fn Writer::subgroup_text(
  self : Writer,
  frame : Frame,
  sg : @moonnaga.SubgroupExpr,
) -> String {
  let name = match sg.op {
    @moonnaga.Add => "subgroupAdd"
    @moonnaga.Mul => "subgroupMul"
    @moonnaga.Min => "subgroupMin"
    @moonnaga.Max => "subgroupMax"
    @moonnaga.And => "subgroupAnd"
    @moonnaga.Or => "subgroupOr"
    @moonnaga.Xor => "subgroupXor"
    @moonnaga.ExclusiveAdd => "subgroupExclusiveAdd"
    @moonnaga.ExclusiveMul => "subgroupExclusiveMul"
    @moonnaga.InclusiveAdd => "subgroupInclusiveAdd"
    @moonnaga.InclusiveMul => "subgroupInclusiveMul"
    @moonnaga.Broadcast => "subgroupBroadcast"
    @moonnaga.BroadcastFirst => "subgroupBroadcastFirst"
    @moonnaga.Shuffle => "subgroupShuffle"
    @moonnaga.ShuffleXor => "subgroupShuffleXor"
    @moonnaga.ShuffleUp => "subgroupShuffleUp"
    @moonnaga.ShuffleDown => "subgroupShuffleDown"
    @moonnaga.Ballot => "subgroupBallot"
    @moonnaga.SubgroupAll => "subgroupAll"
    @moonnaga.SubgroupAny => "subgroupAny"
  }
  let args : Array[String] = []
  match sg.arg {
    Some(a) => args.push(self.expr_text(frame, a))
    None => ()
  }
  match sg.arg2 {
    Some(b) => args.push(self.expr_text(frame, b))
    None => ()
  }
  name + "(" + args.join(", ") + ")"
}

///|
fn math_name(fun : @moonnaga.MathFunction) -> String {
  match fun {
    @moonnaga.Abs => "abs"
    @moonnaga.Min => "min"
    @moonnaga.Max => "max"
    @moonnaga.Clamp => "clamp"
    @moonnaga.Saturate => "saturate"
    @moonnaga.Cos => "cos"
    @moonnaga.Cosh => "cosh"
    @moonnaga.Sin => "sin"
    @moonnaga.Sinh => "sinh"
    @moonnaga.Tan => "tan"
    @moonnaga.Tanh => "tanh"
    @moonnaga.Acos => "acos"
    @moonnaga.Asin => "asin"
    @moonnaga.Atan => "atan"
    @moonnaga.Atan2 => "atan2"
    @moonnaga.Asinh => "asinh"
    @moonnaga.Acosh => "acosh"
    @moonnaga.Atanh => "atanh"
    @moonnaga.Radians => "radians"
    @moonnaga.Degrees => "degrees"
    @moonnaga.Ceil => "ceil"
    @moonnaga.Floor => "floor"
    @moonnaga.Round => "round"
    @moonnaga.Fract => "fract"
    @moonnaga.Trunc => "trunc"
    @moonnaga.Modf => "modf"
    @moonnaga.Frexp => "frexp"
    @moonnaga.Ldexp => "ldexp"
    @moonnaga.Exp => "exp"
    @moonnaga.Exp2 => "exp2"
    @moonnaga.Log => "log"
    @moonnaga.Log2 => "log2"
    @moonnaga.Pow => "pow"
    @moonnaga.Dot => "dot"
    @moonnaga.Dot4I8Packed => "dot4I8Packed"
    @moonnaga.Dot4U8Packed => "dot4U8Packed"
    @moonnaga.Outer => "outer"
    @moonnaga.Cross => "cross"
    @moonnaga.Distance => "distance"
    @moonnaga.Length => "length"
    @moonnaga.Normalize => "normalize"
    @moonnaga.FaceForward => "faceForward"
    @moonnaga.Reflect => "reflect"
    @moonnaga.Refract => "refract"
    @moonnaga.Sign => "sign"
    @moonnaga.Fma => "fma"
    @moonnaga.Mix => "mix"
    @moonnaga.Step => "step"
    @moonnaga.SmoothStep => "smoothstep"
    @moonnaga.Sqrt => "sqrt"
    @moonnaga.InverseSqrt => "inverseSqrt"
    @moonnaga.Inverse => "inverse"
    @moonnaga.Transpose => "transpose"
    @moonnaga.Determinant => "determinant"
    @moonnaga.QuantizeToF16 => "quantizeToF16"
    @moonnaga.CountTrailingZeros => "countTrailingZeros"
    @moonnaga.CountLeadingZeros => "countLeadingZeros"
    @moonnaga.CountOneBits => "countOneBits"
    @moonnaga.ReverseBits => "reverseBits"
    @moonnaga.ExtractBits => "extractBits"
    @moonnaga.InsertBits => "insertBits"
    @moonnaga.FirstTrailingBit => "firstTrailingBit"
    @moonnaga.FirstLeadingBit => "firstLeadingBit"
    @moonnaga.Pack4x8snorm => "pack4x8snorm"
    @moonnaga.Pack4x8unorm => "pack4x8unorm"
    @moonnaga.Pack2x16snorm => "pack2x16snorm"
    @moonnaga.Pack2x16unorm => "pack2x16unorm"
    @moonnaga.Pack2x16float => "pack2x16float"
    @moonnaga.Pack4xI8 => "pack4xI8"
    @moonnaga.Pack4xU8 => "pack4xU8"
    @moonnaga.Pack4xI8Clamp => "pack4xI8Clamp"
    @moonnaga.Pack4xU8Clamp => "pack4xU8Clamp"
    @moonnaga.Unpack4x8snorm => "unpack4x8snorm"
    @moonnaga.Unpack4x8unorm => "unpack4x8unorm"
    @moonnaga.Unpack2x16snorm => "unpack2x16snorm"
    @moonnaga.Unpack2x16unorm => "unpack2x16unorm"
    @moonnaga.Unpack2x16float => "unpack2x16float"
    @moonnaga.Unpack4xI8 => "unpack4xI8"
    @moonnaga.Unpack4xU8 => "unpack4xU8"
  }
}

///|
fn Writer::math_text(
  self : Writer,
  frame : Frame,
  math : @moonnaga.MathExpr,
) -> String {
  let parts = [self.expr_text(frame, math.arg)]
  match math.arg1 {
    Some(handle) => parts.push(self.expr_text(frame, handle))
    None => ()
  }
  match math.arg2 {
    Some(handle) => parts.push(self.expr_text(frame, handle))
    None => ()
  }
  match math.arg3 {
    Some(handle) => parts.push(self.expr_text(frame, handle))
    None => ()
  }
  math_name(math.fun) + "(" + join_with(parts, ", ") + ")"
}

///|
fn Writer::image_sample_text(
  self : Writer,
  frame : Frame,
  sample : @moonnaga.ImageSampleExpr,
) -> String {
  let parts = []
  match sample.depth_ref {
    Some(reference) => {
      parts.push(self.expr_text(frame, sample.image))
      parts.push(self.expr_text(frame, sample.sampler))
      parts.push(self.expr_text(frame, sample.coordinate))
      parts.push(self.expr_text(frame, reference))
    }
    None => {
      match sample.gather {
        Some(g) => {
          let component = match g {
            @moonnaga.X => "0"
            @moonnaga.Y => "1"
            @moonnaga.Z => "2"
            @moonnaga.W => "3"
          }
          parts.push(component)
        }
        None => ()
      }
      parts.push(self.expr_text(frame, sample.image))
      parts.push(self.expr_text(frame, sample.sampler))
      parts.push(self.expr_text(frame, sample.coordinate))
    }
  }
  match sample.array_index {
    Some(index) => parts.push(self.expr_text(frame, index))
    None => ()
  }
  match sample.level {
    @moonnaga.Exact(handle) => {
      let mut position = if sample.depth_ref is Some(_) ||
        sample.gather is Some(_) {
        4
      } else {
        3
      }
      if position > parts.length() {
        position = parts.length()
      }
      parts.insert(position, self.expr_text(frame, handle))
    }
    @moonnaga.Bias(handle) => parts.push(self.expr_text(frame, handle))
    @moonnaga.Gradient(dx, dy) => {
      parts.push(self.expr_text(frame, dx))
      parts.push(self.expr_text(frame, dy))
    }
    _ => ()
  }
  match sample.offset {
    Some(handle) => parts.push(self.expr_text(frame, handle))
    None => ()
  }
  let name = if sample.depth_ref is Some(_) {
    if sample.gather is Some(_) {
      "textureGatherCompare"
    } else if sample.level == @moonnaga.Auto {
      "textureSampleCompare"
    } else {
      "textureSampleCompareLevel"
    }
  } else if sample.gather is Some(_) {
    "textureGather"
  } else {
    match sample.level {
      @moonnaga.Auto => "textureSample"
      @moonnaga.Exact(_) => "textureSampleLevel"
      @moonnaga.Bias(_) => "textureSampleBias"
      @moonnaga.Gradient(_, _) => "textureSampleGrad"
      @moonnaga.Zero => "textureSampleLevel"
    }
  }
  name + "(" + join_with(parts, ", ") + ")"
}

///|
fn Writer::image_load_text(
  self : Writer,
  frame : Frame,
  load : @moonnaga.ImageLoadExpr,
) -> String {
  let parts = [
    self.expr_text(frame, load.image),
    self.expr_text(frame, load.coordinate),
  ]
  match load.array_index {
    Some(index) => parts.push(self.expr_text(frame, index))
    None => ()
  }
  match load.level {
    Some(level) => parts.push(self.expr_text(frame, level))
    None => ()
  }
  match load.sample {
    Some(sample) => parts.push(self.expr_text(frame, sample))
    None => ()
  }
  "textureLoad(" + join_with(parts, ", ") + ")"
}

///|
/// The text of an expression that lives at module scope.
fn Writer::module_const_text(
  self : Writer,
  handle : @moonnaga.Handle,
) -> String {
  match self.expr_names.get(handle.to_int()) {
    Some(name) => return name
    None => ()
  }
  match self.shader.const_expressions.get(handle) {
    @moonnaga.Literal(literal) => self.literal_text(literal)
    @moonnaga.Constant(constant) => self.const_name(constant)
    @moonnaga.Override(over) => self.shader.overrides.get(over).name
    @moonnaga.ZeroValue(ty) => self.type_text(ty) + "()"
    @moonnaga.Compose(compose) => {
      let parts = []
      for component in compose.components {
        parts.push(self.module_const_text(component))
      }
      self.type_text(compose.ty) + "(" + join_with(parts, ", ") + ")"
    }
    @moonnaga.Splat(splat) =>
      "vec" +
      splat.size.to_int().to_string() +
      "(" +
      self.module_const_text(splat.value) +
      ")"
    @moonnaga.Unary(unary) => {
      let operand = self.module_const_text(unary.expr)
      match unary.op {
        @moonnaga.Negate => "(-" + operand + ")"
        @moonnaga.LogicalNot => "(!" + operand + ")"
        @moonnaga.BitwiseNot => "(~" + operand + ")"
      }
    }
    @moonnaga.Binary(binary) =>
      "(" +
      self.module_const_text(binary.left) +
      " " +
      binary_text(binary.op) +
      " " +
      self.module_const_text(binary.right) +
      ")"
    @moonnaga.AccessIndex(access) =>
      self.module_const_text(access.base) + "[" + access.index.to_string() + "]"
    @moonnaga.As(convert) => self.module_const_text(convert.expr)
    @moonnaga.Math(math) => {
      let parts = [self.module_const_text(math.arg)]
      match math.arg1 {
        Some(handle) => parts.push(self.module_const_text(handle))
        None => ()
      }
      match math.arg2 {
        Some(handle) => parts.push(self.module_const_text(handle))
        None => ()
      }
      math_name(math.fun) + "(" + join_with(parts, ", ") + ")"
    }
    _ => "0"
  }
}
