// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// A chain of `OpAccessChain` for a pointer base, or `OpCompositeExtract` when
/// the base is a value.
fn Writer::access_chain(
  self : Writer,
  base : @moonnaga.Handle,
  dynamic_index : Word?,
  static_index : @moonnaga.Handle,
) -> Word raise SpvError {
  let base_id = self.expression(base)
  if self.is_pointer(base) {
    let index = match dynamic_index {
      Some(index) => index
      None => self.uint_constant(static_index.to_int().reinterpret_as_uint())
    }
    let self_type = self.expr_type(base)
    let element = self.index_type(self_type, static_index)
    let result_type = self.builder.emit_typed(op_type_pointer, [
      self.pointer_class(base),
      self.type_word(element),
    ])
    self.builder.emit_result(op_access_chain, result_type, [base_id, index])
  } else {
    let index = match dynamic_index {
      Some(_) => unsupported("a dynamic index into a value")
      None => static_index.to_int().reinterpret_as_uint()
    }
    self.builder.emit_result(
      op_composite_extract,
      self.type_word(self.index_type(self.expr_type(base), static_index)),
      [base_id, index],
    )
  }
}

///|
/// The type one element of an indexable type has.
fn Writer::index_type(
  self : Writer,
  container : @moonnaga.Handle,
  index : @moonnaga.Handle,
) -> @moonnaga.Handle raise SpvError {
  match self.shader.types.get(container).inner {
    @moonnaga.Array(array) => array.base
    @moonnaga.Vector(vector) =>
      self.vector_scalar_handle(container, vector.scalar)
    @moonnaga.Matrix(matrix) => self.vector_handle(matrix.rows, matrix.scalar)
    @moonnaga.Struct(structure) =>
      if index.to_int() >= 0 && index.to_int() < structure.members.length() {
        structure.members[index.to_int()].ty
      } else {
        unsupported("a struct field that does not exist")
      }
    _ => unsupported("an index into a type that cannot be indexed")
  }
}

///|
fn Writer::binary(
  self : Writer,
  binary : @moonnaga.BinaryExpr,
  ty : @moonnaga.Handle,
) -> Word raise SpvError {
  let left = self.expression(binary.left)
  let right = self.expression(binary.right)
  let left_type = self.expr_type(binary.left)
  let scalar = self.shader.scalar_of(left_type)
  let is_float = match scalar {
    Some(scalar) => scalar.is_float()
    None =>
      match self.shader.type_inner(left_type) {
        @moonnaga.Matrix(matrix) => matrix.scalar.is_float()
        _ => false
      }
  }
  let is_signed = match scalar {
    Some(scalar) => scalar.kind == @moonnaga.Sint
    None => false
  }
  let opcode = match binary.op {
    @moonnaga.Add => if is_float { op_f_add } else { op_i_add }
    @moonnaga.Subtract => if is_float { op_f_sub } else { op_i_sub }
    @moonnaga.Multiply =>
      match
        (
          self.shader.type_inner(left_type),
          self.shader.type_inner(self.expr_type(binary.right)),
        ) {
        (@moonnaga.Matrix(_), @moonnaga.Vector(_)) => op_matrix_times_vector
        (@moonnaga.Vector(_), @moonnaga.Matrix(_)) => op_vector_times_matrix
        (@moonnaga.Matrix(_), @moonnaga.Matrix(_)) => op_matrix_times_matrix
        (@moonnaga.Matrix(_), @moonnaga.Scalar(_)) => op_vector_times_scalar
        (@moonnaga.Scalar(_), @moonnaga.Matrix(_)) => op_vector_times_scalar
        (@moonnaga.Vector(_), @moonnaga.Scalar(_)) => op_vector_times_scalar
        (@moonnaga.Scalar(_), @moonnaga.Vector(_)) => op_vector_times_scalar
        _ => if is_float { op_f_mul } else { op_i_mul }
      }
    @moonnaga.Divide =>
      if is_float {
        op_f_div
      } else if is_signed {
        op_s_div
      } else {
        op_u_div
      }
    @moonnaga.Modulo =>
      if is_float {
        op_f_mod
      } else if is_signed {
        op_s_rem
      } else {
        op_u_mod
      }
    @moonnaga.Equal => if is_float { op_f_ord_equal } else { op_i_equal }
    @moonnaga.NotEqual =>
      if is_float {
        op_f_ord_not_equal
      } else {
        op_i_not_equal
      }
    @moonnaga.Less =>
      if is_float {
        op_f_ord_less_than
      } else if is_signed {
        op_s_less_than
      } else {
        op_u_less_than
      }
    @moonnaga.LessEqual =>
      if is_float {
        op_f_ord_less_than_equal
      } else if is_signed {
        op_s_less_than_equal
      } else {
        op_u_less_than_equal
      }
    @moonnaga.Greater =>
      if is_float {
        op_f_ord_greater_than
      } else if is_signed {
        op_s_greater_than
      } else {
        op_u_greater_than
      }
    @moonnaga.GreaterEqual =>
      if is_float {
        op_f_ord_greater_than_equal
      } else if is_signed {
        op_s_greater_than_equal
      } else {
        op_u_greater_than_equal
      }
    @moonnaga.LogicalAnd => op_logical_and
    @moonnaga.LogicalOr => op_logical_or
    @moonnaga.And => op_bitwise_and
    @moonnaga.InclusiveOr => op_bitwise_or
    @moonnaga.ExclusiveOr => op_bitwise_xor
    @moonnaga.ShiftLeft => op_shift_left_logical
    @moonnaga.ShiftRight =>
      if is_signed {
        op_shift_right_arithmetic
      } else {
        op_shift_right_logical
      }
  }
  self.builder.emit_result(opcode, self.type_word(ty), [left, right])
}

///|
fn Writer::unary(
  self : Writer,
  unary : @moonnaga.UnaryExpr,
  ty : @moonnaga.Handle,
) -> Word raise SpvError {
  let value = self.expression(unary.expr)
  let scalar = self.shader.scalar_of(self.expr_type(unary.expr))
  let is_float = match scalar {
    Some(scalar) => scalar.is_float()
    None => false
  }
  let opcode = match unary.op {
    @moonnaga.Negate => if is_float { op_f_negate } else { op_s_negate }
    @moonnaga.LogicalNot => op_logical_not
    @moonnaga.BitwiseNot => op_not
  }
  self.builder.emit_result(opcode, self.type_word(ty), [value])
}

///|
/// The storage class a pointer to this expression's data lives in.
fn Writer::pointer_class(self : Writer, base : @moonnaga.Handle) -> Word {
  match self.current {
    Some(function) => {
      let index = base.to_int()
      if index >= 0 && index < function.expr_spaces.length() {
        match function.expr_spaces[index] {
          Some(space) => self.storage_class(space)
          None => class_function
        }
      } else {
        class_function
      }
    }
    None => class_function
  }
}

///|
/// The address space of a global variable.
fn Writer::global_space(
  self : Writer,
  handle : @moonnaga.Handle,
) -> @moonnaga.AddressSpace {
  self.shader.global_variables.get(handle).space
}
