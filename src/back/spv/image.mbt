// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// The sampled-image type of a texture, which is what a sampler and an image pair
/// up into.
fn Writer::sampled_image_type(
  self : Writer,
  texel : @moonnaga.Handle,
) -> @moonnaga.Handle raise SpvError {
  for index in 0..<self.shader.types.len() {
    let handle = @moonnaga.Handle::new(index)
    match self.shader.types.get(handle).inner {
      @moonnaga.Image(_) => return handle
      _ => ()
    }
  }
  ignore(texel)
  unsupported("a texture type the shader never declared")
}

///|
/// The extended instruction number of a math function in `GLSL.std.450`.
fn glsl_number(fun : @moonnaga.MathFunction) -> Word? {
  match fun {
    @moonnaga.Round => Some(1)
    @moonnaga.Trunc => Some(3)
    @moonnaga.Abs => Some(4)
    @moonnaga.Sign => Some(6)
    @moonnaga.Floor => Some(8)
    @moonnaga.Ceil => Some(9)
    @moonnaga.Fract => Some(10)
    @moonnaga.Radians => Some(11)
    @moonnaga.Degrees => Some(12)
    @moonnaga.Sin => Some(13)
    @moonnaga.Cos => Some(14)
    @moonnaga.Tan => Some(15)
    @moonnaga.Asin => Some(16)
    @moonnaga.Acos => Some(17)
    @moonnaga.Atan => Some(18)
    @moonnaga.Sinh => Some(19)
    @moonnaga.Cosh => Some(20)
    @moonnaga.Tanh => Some(21)
    @moonnaga.Asinh => Some(22)
    @moonnaga.Acosh => Some(23)
    @moonnaga.Atanh => Some(24)
    @moonnaga.Atan2 => Some(25)
    @moonnaga.Pow => Some(26)
    @moonnaga.Exp => Some(27)
    @moonnaga.Log => Some(28)
    @moonnaga.Exp2 => Some(29)
    @moonnaga.Log2 => Some(30)
    @moonnaga.Sqrt => Some(31)
    @moonnaga.InverseSqrt => Some(32)
    @moonnaga.Determinant => Some(33)
    @moonnaga.Inverse => Some(34)
    @moonnaga.Min => Some(37)
    @moonnaga.Max => Some(40)
    @moonnaga.Clamp => Some(43)
    @moonnaga.Mix => Some(46)
    @moonnaga.Step => Some(48)
    @moonnaga.SmoothStep => Some(49)
    @moonnaga.Fma => Some(50)
    @moonnaga.Ldexp => Some(53)
    @moonnaga.Length => Some(66)
    @moonnaga.Distance => Some(67)
    @moonnaga.Cross => Some(68)
    @moonnaga.Normalize => Some(69)
    @moonnaga.FaceForward => Some(70)
    @moonnaga.Reflect => Some(71)
    @moonnaga.Refract => Some(72)
    @moonnaga.Transpose => Some(84)
    _ => None
  }
}

///|
fn Writer::math_call(
  self : Writer,
  math : @moonnaga.MathExpr,
  ty : @moonnaga.Handle,
) -> Word raise SpvError {
  let number = match glsl_number(math.fun) {
    Some(number) => number
    None => unsupported("this math function in SPIR-V")
  }
  let arguments = [self.glsl_id, number, self.expression(math.arg)]
  match math.arg1 {
    Some(handle) => arguments.push(self.expression(handle))
    None => ()
  }
  match math.arg2 {
    Some(handle) => arguments.push(self.expression(handle))
    None => ()
  }
  match math.arg3 {
    Some(handle) => arguments.push(self.expression(handle))
    None => ()
  }
  self.builder.emit_result(op_ext_inst, self.type_word(ty), arguments)
}

///|
fn Writer::convert(
  self : Writer,
  convert : @moonnaga.AsExpr,
  ty : @moonnaga.Handle,
) -> Word raise SpvError {
  let source = self.expr_type(convert.expr)
  let source_scalar = self.shader.scalar_of(source)
  let target_scalar = self.shader.scalar_of(ty)
  let value = self.expression(convert.expr)
  let opcode = match (source_scalar, target_scalar) {
    (Some(from), Some(to)) =>
      if from.kind == to.kind && from.width == to.width {
        op_bitcast
      } else {
        match (from.kind, to.kind) {
          (@moonnaga.Sint, @moonnaga.Float)
          | (@moonnaga.Uint, @moonnaga.Float) =>
            if from.kind == @moonnaga.Sint {
              op_convert_s_to_f
            } else {
              op_convert_u_to_f
            }
          (@moonnaga.Float, @moonnaga.Sint)
          | (@moonnaga.Float, @moonnaga.Uint) =>
            if to.kind == @moonnaga.Sint {
              op_convert_f_to_s
            } else {
              op_convert_f_to_u
            }
          _ => op_bitcast
        }
      }
    _ => op_bitcast
  }
  self.builder.emit_result(opcode, self.type_word(ty), [value])
}
