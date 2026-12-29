// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// The integer value of a constant expression, for an array length or a template
/// argument.
fn Builder::const_int(self : Builder, expr : Expr) -> Int32 raise Failed {
  let span = expr_span(expr)
  let handle = self.lower_value(expr)
  let value = self.fold(handle)
  match value {
    Some(Int(number)) => number.to_int()
    Some(_) => fail("expected an integer", span)
    None => fail("expected a constant expression", span)
  }
}

///|
/// Reads a number literal into the value and the type WGSL gives it.
fn literal_of_number(
  number : NumberLit,
  span : @moonnaga.Span,
) -> (@moonnaga.Literal, @moonnaga.Scalar) raise Failed {
  match number.suffix {
    Float => {
      let value = float_of_text(number.text, span)
      (@moonnaga.F32(Float::from_double(value)), @moonnaga.scalar_f32)
    }
    Half => {
      let value = float_of_text(number.text, span)
      (@moonnaga.F16(@fp.F16::of_f64(value)), @moonnaga.scalar_f16)
    }
    DoubleSuffix => {
      let value = float_of_text(number.text, span)
      (@moonnaga.F64(value), @moonnaga.scalar_f64)
    }
    LongSigned => {
      let value = integer_of_text(number.text, span, 10)
      (@moonnaga.I64(value), @moonnaga.scalar_i64)
    }
    LongUnsigned => {
      let value = integer_of_text(number.text, span, 10)
      (@moonnaga.U64(value.reinterpret_as_uint64()), @moonnaga.scalar_u64)
    }
    DoubleHalf => {
      let value = float_of_text(number.text, span)
      (@moonnaga.F64(value), @moonnaga.scalar_f64)
    }
    Signed => {
      let value = integer_of_text(number.text, span, 10)
      (@moonnaga.I32(value.to_int()), @moonnaga.scalar_i32)
    }
    Unsigned => {
      let value = integer_of_text(number.text, span, 10)
      (@moonnaga.U32(value.to_uint()), @moonnaga.scalar_u32)
    }
    Plain =>
      if number.is_float {
        let value = float_of_text(number.text, span)
        (
          @moonnaga.AbstractFloat(value),
          @moonnaga.Scalar::new(AbstractFloat, 8),
        )
      } else {
        let value = integer_of_text(number.text, span, 0)
        (@moonnaga.AbstractInt(value), @moonnaga.Scalar::new(AbstractInt, 8))
      }
  }
}

///|
/// The integer value of a literal, for the places that need one right away.
fn int_of_number(
  number : NumberLit,
  span : @moonnaga.Span,
) -> Int32 raise Failed {
  if number.is_float {
    return fail("expected an integer", span)
  }
  let radix = if number.text.has_prefix("0x") || number.text.has_prefix("0X") {
    0
  } else {
    10
  }
  integer_of_text(number.text, span, radix).to_int()
}

///|
/// Replaces a literal with one of another scalar type, which is how an abstract
/// literal picks up the width its context asks for.
fn Builder::coerce(
  self : Builder,
  handle : @moonnaga.Handle,
  target : @moonnaga.Handle,
) -> Unit {
  if self.type_of(handle) == target {
    return
  }
  let target_scalar = match self.shader().type_inner(target) {
    Scalar(scalar) => scalar
    _ => return
  }
  let expr = self.exprs.get(handle)
  match expr {
    @moonnaga.Literal(literal) => {
      let converted = convert_literal(literal, target_scalar)
      self.exprs.set(handle, @moonnaga.Literal(converted))
      self.kinds[handle.to_int()] = Plain(target)
    }
    @moonnaga.ZeroValue(_) => self.kinds[handle.to_int()] = Plain(target)
    _ => ()
  }
}

///|
fn convert_literal(
  literal : @moonnaga.Literal,
  target : @moonnaga.Scalar,
) -> @moonnaga.Literal {
  let as_double = match literal {
    AbstractInt(value) => value.to_double()
    AbstractFloat(value) => value
    I32(value) => value.to_double()
    U32(value) => value.to_double()
    F32(value) => value.to_double()
    F64(value) => value
    _ => 0.0
  }
  match target.kind {
    Float =>
      if target.width == 8 {
        F64(as_double)
      } else {
        F32(Float::from_double(as_double))
      }
    Sint => I32(as_double.to_int())
    Uint => U32(as_double.to_uint())
    Bool => Bool(as_double != 0.0)
    AbstractInt => AbstractInt(as_double.to_int64())
    AbstractFloat => AbstractFloat(as_double)
  }
}

///|
/// The concrete type an inferred type settles on: an abstract integer becomes
/// `i32` and an abstract float becomes `f32`, as WGSL specifies.
fn Builder::concretize(
  self : Builder,
  handle : @moonnaga.Handle,
) -> @moonnaga.Handle {
  match self.shader().type_inner(handle) {
    Scalar(scalar) =>
      if scalar.kind == AbstractInt {
        self.types.scalar_type(@moonnaga.scalar_i32)
      } else if scalar.kind == AbstractFloat {
        self.types.scalar_type(@moonnaga.scalar_f32)
      } else {
        handle
      }
    Vector(vector) =>
      if vector.scalar.is_abstract() {
        let scalar = if vector.scalar.kind == AbstractInt {
          @moonnaga.scalar_i32
        } else {
          @moonnaga.scalar_f32
        }
        self.types.vector_type(vector.size, scalar)
      } else {
        handle
      }
    Matrix(matrix) =>
      if matrix.scalar.is_abstract() {
        self.types.matrix_type(
          matrix.columns,
          matrix.rows,
          @moonnaga.scalar_f32,
        )
      } else {
        handle
      }
    _ => handle
  }
}

///|
fn Builder::zero_value(
  self : Builder,
  ty : @moonnaga.Handle,
) -> @moonnaga.Handle {
  self.emit(@moonnaga.ZeroValue(ty), Plain(ty))
}
