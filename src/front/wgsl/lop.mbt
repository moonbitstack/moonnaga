// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
fn Builder::lower_unary(
  self : Builder,
  op : UnaryOp,
  inner : Expr,
  span : @moonnaga.Span,
) -> @moonnaga.Handle raise Failed {
  match op {
    Deref => {
      let handle = self.lower_expr(inner)
      match self.kind_of(handle) {
        Reference(_, _) => handle
        Plain(_) => fail("`*` needs a pointer", span)
      }
    }
    AddressOf => {
      let handle = self.lower_expr(inner)
      match self.kind_of(handle) {
        Reference(_, _) => handle
        Plain(_) => fail("`&` needs a reference", span)
      }
    }
    Negate | LogicalNot | BitwiseNot => {
      let value = self.lower_value(inner)
      let ty = self.type_of(value)
      let operator = match op {
        Negate => @moonnaga.Negate
        LogicalNot => @moonnaga.LogicalNot
        _ => @moonnaga.BitwiseNot
      }
      self.emit(@moonnaga.Unary({ op: operator, expr: value, }), Plain(ty))
    }
  }
}

///|
/// Brings two operands to one type.
fn Builder::coerce_pair(
  self : Builder,
  left : @moonnaga.Handle,
  right : @moonnaga.Handle,
) -> Unit {
  let left_ty = self.type_of(left)
  let right_ty = self.type_of(right)
  if left_ty == right_ty {
    return
  }
  let left_scalar = self.shader().scalar_of(left_ty)
  let right_scalar = self.shader().scalar_of(right_ty)
  match (left_scalar, right_scalar) {
    (Some(left_scalar), Some(right_scalar)) =>
      if left_scalar.is_abstract() && !right_scalar.is_abstract() {
        self.coerce(left, right_ty)
      } else if right_scalar.is_abstract() && !left_scalar.is_abstract() {
        self.coerce(right, left_ty)
      } else if left_scalar.is_abstract() && right_scalar.is_abstract() {
        if left_scalar.kind == AbstractFloat ||
          right_scalar.kind == AbstractFloat {
          let float_ty = self.types.scalar_type(
            @moonnaga.Scalar::new(AbstractFloat, 8),
          )
          self.coerce(left, float_ty)
          self.coerce(right, float_ty)
        }
      }
    _ => ()
  }
}

///|
fn Builder::lower_binary(
  self : Builder,
  op : BinaryOp,
  left_expr : Expr,
  right_expr : Expr,
  span : @moonnaga.Span,
) -> @moonnaga.Handle raise Failed {
  let mut left = self.lower_value(left_expr)
  let mut right = self.lower_value(right_expr)
  self.coerce_pair(left, right)
  match
    (
      self.shader().components_of(self.type_of(left)),
      self.shader().components_of(self.type_of(right)),
    ) {
    (Some(1), Some(count)) =>
      if count > 1 {
        let target = self.type_of(right)
        if self.scalar_kind_matches(self.type_of(left), target) {
          left = self.splat_to(left, target)
        }
      }
    (Some(count), Some(1)) =>
      if count > 1 {
        let target = self.type_of(left)
        if self.scalar_kind_matches(self.type_of(right), target) {
          right = self.splat_to(right, target)
        }
      }
    _ => ()
  }
  let left_ty = self.type_of(left)
  let right_ty = self.type_of(right)
  let operator = match op {
    Add => @moonnaga.BinaryOperator::Add
    Subtract => @moonnaga.BinaryOperator::Subtract
    Multiply => @moonnaga.BinaryOperator::Multiply
    Divide => @moonnaga.BinaryOperator::Divide
    Modulo => @moonnaga.BinaryOperator::Modulo
    Equal => @moonnaga.BinaryOperator::Equal
    NotEqual => @moonnaga.BinaryOperator::NotEqual
    Less => @moonnaga.BinaryOperator::Less
    LessEqual => @moonnaga.BinaryOperator::LessEqual
    Greater => @moonnaga.BinaryOperator::Greater
    GreaterEqual => @moonnaga.BinaryOperator::GreaterEqual
    And => @moonnaga.BinaryOperator::And
    Or => @moonnaga.BinaryOperator::InclusiveOr
    Xor => @moonnaga.BinaryOperator::ExclusiveOr
    LogicalAnd => @moonnaga.BinaryOperator::LogicalAnd
    LogicalOr => @moonnaga.BinaryOperator::LogicalOr
    ShiftLeft => @moonnaga.BinaryOperator::ShiftLeft
    ShiftRight => @moonnaga.BinaryOperator::ShiftRight
  }
  let result_ty = match op {
    Equal | NotEqual | Less | LessEqual | Greater | GreaterEqual =>
      self.comparison_result(left_ty, span)
    LogicalAnd | LogicalOr => left_ty
    ShiftLeft | ShiftRight => left_ty
    Multiply => self.multiply_result(left_ty, right_ty, span)
    _ => left_ty
  }
  self.emit(@moonnaga.Binary({ op: operator, left, right, }), Plain(result_ty))
}

///|
fn Builder::comparison_result(
  self : Builder,
  operand : @moonnaga.Handle,
  span : @moonnaga.Span,
) -> @moonnaga.Handle raise Failed {
  match self.shader().type_inner(operand) {
    Scalar(_) => self.types.scalar_type(@moonnaga.boolean())
    Vector(vector) => self.types.vector_type(vector.size, @moonnaga.boolean())
    _ => fail("a comparison needs scalars or vectors", span)
  }
}

///|
fn Builder::multiply_result(
  self : Builder,
  left : @moonnaga.Handle,
  right : @moonnaga.Handle,
  span : @moonnaga.Span,
) -> @moonnaga.Handle raise Failed {
  let left_inner = self.shader().type_inner(left)
  let right_inner = self.shader().type_inner(right)
  match (left_inner, right_inner) {
    (Matrix(matrix), Vector(_vector)) =>
      self.types.vector_type(matrix.rows, matrix.scalar)
    (Vector(vector), Matrix(matrix)) =>
      if vector.size == matrix.rows {
        self.types.vector_type(matrix.columns, matrix.scalar)
      } else {
        fail("the vector and the matrix do not fit", span)
      }
    (Matrix(left_matrix), Matrix(right_matrix)) =>
      if left_matrix.rows == right_matrix.columns {
        self.types.matrix_type(
          left_matrix.columns,
          right_matrix.rows,
          left_matrix.scalar,
        )
      } else {
        fail("the matrices do not fit", span)
      }
    (Matrix(_), Scalar(_)) => left
    (Scalar(_), Matrix(_)) => right
    (Vector(_), Scalar(_)) => left
    (Scalar(_), Vector(_)) => right
    _ => left
  }
}

///|
fn Builder::scalar_kind_matches(
  self : Builder,
  source : @moonnaga.Handle,
  target : @moonnaga.Handle,
) -> Bool {
  match (self.shader().scalar_of(source), self.shader().scalar_of(target)) {
    (Some(a), Some(b)) => a.kind == b.kind || a.is_abstract()
    _ => false
  }
}

///|
fn Builder::splat_to(
  self : Builder,
  value : @moonnaga.Handle,
  target : @moonnaga.Handle,
) -> @moonnaga.Handle {
  match self.shader().type_inner(target) {
    Vector(vector) => {
      let scalar_ty = self.types.scalar_type(vector.scalar)
      self.coerce(value, scalar_ty)
      self.emit(Splat({ size: vector.size, value, }), Plain(target))
    }
    _ => value
  }
}
