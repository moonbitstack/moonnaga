// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Lowers an expression, returning the handle of either a value or a pointer.
fn Builder::lower_expr(
  self : Builder,
  expr : Expr,
) -> @moonnaga.Handle raise Failed {
  match expr {
    Number(number, span) => {
      let (literal, scalar) = literal_of_number(number, span)
      let ty = self.types.scalar_type(scalar)
      self.emit(@moonnaga.Literal(literal), Plain(ty))
    }
    Bool(value, _) => {
      let ty = self.types.scalar_type(@moonnaga.boolean())
      self.emit(@moonnaga.Literal(@moonnaga.Bool(value)), Plain(ty))
    }
    Ident(name, span) => self.lower_ident(name, span)
    UnaryApply(op, inner, span) => self.lower_unary(op, inner, span)
    BinaryApply(op, left, right, span) =>
      self.lower_binary(op, left, right, span)
    Invoke(name, args, call_args, span) =>
      self.lower_call(name, args, call_args, span)
    Bitcast(args, inner, span) => self.lower_bitcast(args, inner, span)
    Index(base, index, span) => self.lower_index(base, index, span)
    Member(base, field, span) => self.lower_member(base, field, span)
  }
}

///|
/// The value of an expression, loading it first when it is a reference.
fn Builder::lower_value(
  self : Builder,
  expr : Expr,
) -> @moonnaga.Handle raise Failed {
  let handle = self.lower_expr(expr)
  self.as_value(handle)
}

///|
fn Builder::lower_ident(
  self : Builder,
  name : String,
  span : @moonnaga.Span,
) -> @moonnaga.Handle raise Failed {
  match self.lookup(name) {
    Some(binding) =>
      match binding {
        Value(handle, _) => handle
        Local(variable, ty) =>
          self.emit(
            @moonnaga.LocalVariable(variable),
            Reference(ty, @moonnaga.Function),
          )
        Global(variable, ty, space) =>
          self.emit(@moonnaga.GlobalVariable(variable), Reference(ty, space))
        Constant(constant, ty) =>
          self.emit(@moonnaga.Constant(constant), Plain(ty))
        Override(over, ty) => self.emit(@moonnaga.Override(over), Plain(ty))
      }
    None =>
      match self.consts.get(name) {
        Some(entry) =>
          self.emit(@moonnaga.Constant(entry.handle), Plain(entry.ty))
        None =>
          match self.override_names.get(name) {
            Some(over) => {
              let ty = self.shader().overrides.get(over).ty
              self.emit(@moonnaga.Override(over), Plain(ty))
            }
            None =>
              match self.globals.get(name) {
                Some(variable) => {
                  let global = self.shader().global_variables.get(variable)
                  if global.space == @moonnaga.Handle {
                    self.emit(
                      @moonnaga.GlobalVariable(variable),
                      Plain(global.ty),
                    )
                  } else {
                    self.emit(
                      @moonnaga.GlobalVariable(variable),
                      Reference(global.ty, global.space),
                    )
                  }
                }
                None => fail("`\{name}` is not declared", span)
              }
          }
      }
  }
}

///|
fn Builder::lower_index(
  self : Builder,
  base_expr : Expr,
  index_expr : Expr,
  span : @moonnaga.Span,
) -> @moonnaga.Handle raise Failed {
  let base = self.lower_expr(base_expr)
  let index = self.lower_value(index_expr)
  let (container, space) = match self.kind_of(base) {
    Reference(ty, space) => (ty, Some(space))
    Plain(ty) => (ty, None)
  }
  let element = self.index_element(container, span)
  let result = match space {
    Some(space) => Reference(element, space)
    None => Plain(element)
  }
  match index_literal(self.exprs.get(index)) {
    Some(constant_index) =>
      self.emit(@moonnaga.AccessIndex({ base, index: constant_index, }), result)
    None => self.emit(@moonnaga.Access({ base, index, }), result)
  }
}

///|
fn Builder::index_element(
  self : Builder,
  container : @moonnaga.Handle,
  span : @moonnaga.Span,
) -> @moonnaga.Handle raise Failed {
  match self.shader().type_inner(container) {
    Array(array) => array.base
    Vector(vector) => self.types.scalar_type(vector.scalar)
    Matrix(matrix) => self.types.vector_type(matrix.rows, matrix.scalar)
    BindingArray(array) => array.base
    _ => fail("this value cannot be indexed", span)
  }
}

///|
fn index_literal(expr : @moonnaga.Expression) -> Int32? {
  match expr {
    @moonnaga.Literal(AbstractInt(value)) => Some(value.to_int())
    @moonnaga.Literal(I32(value)) => Some(value)
    @moonnaga.Literal(U32(value)) => Some(value.reinterpret_as_int())
    _ => None
  }
}

///|
fn Builder::lower_member(
  self : Builder,
  base_expr : Expr,
  field : String,
  span : @moonnaga.Span,
) -> @moonnaga.Handle raise Failed {
  let base = self.lower_expr(base_expr)
  let (container, space) = match self.kind_of(base) {
    Reference(ty, space) => (ty, Some(space))
    Plain(ty) => (ty, None)
  }
  match self.shader().type_inner(container) {
    Struct(structure) => {
      let mut found = None
      for index in 0..<structure.members.length() {
        if structure.members[index].name == field {
          found = Some(index)
        }
      }
      match found {
        Some(index) => {
          let member_ty = structure.members[index].ty
          let result = match space {
            Some(space) => Reference(member_ty, space)
            None => Plain(member_ty)
          }
          self.emit(@moonnaga.AccessIndex({ base, index, }), result)
        }
        None => fail("`\{field}` is not a field of this struct", span)
      }
    }
    Vector(vector) => {
      let pattern = swizzle_pattern(field, span)
      if pattern.length() == 1 {
        let result = match space {
          Some(space) => Reference(self.types.scalar_type(vector.scalar), space)
          None => Plain(self.types.scalar_type(vector.scalar))
        }
        self.emit(
          @moonnaga.AccessIndex({ base, index: pattern[0].to_int(), }),
          result,
        )
      } else {
        let size = match @moonnaga.VectorSize::from_int(pattern.length()) {
          Some(size) => size
          None => fail("a swizzle has two, three or four components", span)
        }
        let ty = self.types.vector_type(size, vector.scalar)
        self.emit(
          @moonnaga.Swizzle({ size, vector: base, pattern, }),
          Plain(ty),
        )
      }
    }
    _ => fail("`\{field}` is not a field of this value", span)
  }
}

///|
fn swizzle_pattern(
  field : String,
  span : @moonnaga.Span,
) -> Array[@moonnaga.SwizzleComponent] raise Failed {
  let pattern = []
  let mut first_is_colour = None
  for ch in field {
    let component = match ch {
      'x' => Some((@moonnaga.SwizzleComponent::X, false))
      'y' => Some((@moonnaga.SwizzleComponent::Y, false))
      'z' => Some((@moonnaga.SwizzleComponent::Z, false))
      'w' => Some((@moonnaga.SwizzleComponent::W, false))
      'r' => Some((@moonnaga.SwizzleComponent::X, true))
      'g' => Some((@moonnaga.SwizzleComponent::Y, true))
      'b' => Some((@moonnaga.SwizzleComponent::Z, true))
      'a' => Some((@moonnaga.SwizzleComponent::W, true))
      _ => None
    }
    match component {
      Some((component, is_colour)) => {
        match first_is_colour {
          None => first_is_colour = Some(is_colour)
          Some(first) =>
            if first != is_colour {
              fail("a swizzle cannot mix `xyzw` and `rgba`", span)
            }
        }
        pattern.push(component)
      }
      None => fail("`\{field}` is not a swizzle", span)
    }
  }
  pattern
}
