// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
fn Builder::lower_assign(
  self : Builder,
  target : Expr,
  op : AssignOp,
  value : Expr,
  span : @moonnaga.Span,
  out : Array[@moonnaga.Statement],
) -> Unit raise Failed {
  let handle = self.lower_expr(value)
  self.lower_assign_with(target, op, handle, span, out)
}

///|
fn Builder::lower_assign_with(
  self : Builder,
  target : Expr,
  op : AssignOp,
  value : @moonnaga.Handle,
  _span : @moonnaga.Span,
  out : Array[@moonnaga.Statement],
) -> Unit raise Failed {
  match target {
    Ident("_", _) => {
      ignore(self.as_value(value))
      ()
    }
    _ => {
      let reference = self.as_reference(self.lower_expr(target))
      let pointee = self.type_of(reference)
      self.coerce(value, pointee)
      let stored = if op == AssignOp::Assign {
        value
      } else {
        let current = self.as_value(reference)
        let operator = match op {
          Add => @moonnaga.BinaryOperator::Add
          Subtract => @moonnaga.BinaryOperator::Subtract
          Multiply => @moonnaga.BinaryOperator::Multiply
          Divide => @moonnaga.BinaryOperator::Divide
          Modulo => @moonnaga.BinaryOperator::Modulo
          And => @moonnaga.BinaryOperator::And
          Or => @moonnaga.BinaryOperator::InclusiveOr
          Xor => @moonnaga.BinaryOperator::ExclusiveOr
          ShiftLeft => @moonnaga.BinaryOperator::ShiftLeft
          ShiftRight => @moonnaga.BinaryOperator::ShiftRight
          Assign => @moonnaga.BinaryOperator::Add
        }
        self.emit(
          @moonnaga.Binary({ op: operator, left: current, right: value, }),
          Plain(pointee),
        )
      }
      out.push(@moonnaga.Store({ pointer: reference, value: stored, }))
    }
  }
}

///|
fn Builder::lower_let(
  self : Builder,
  name : String,
  ty : TypeExpr?,
  init : Expr?,
) -> Unit raise Failed {
  let handle = match init {
    Some(expr) => self.lower_expr(expr)
    None => fail("a `let` needs an initialiser", @moonnaga.Span::new(0, 0))
  }
  let bound_ty = match ty {
    Some(annotation) => {
      let target = self.resolve_type(annotation)
      self.coerce(handle, target)
      target
    }
    None =>
      match self.kind_of(handle) {
        Reference(base, space) => self.types.pointer_type(base, space)
        Plain(inner) => self.concretize(inner)
      }
  }
  self.name_expression(handle, name)
  self.bind(name, Value(handle, bound_ty))
  self.emits.push(@moonnaga.Emit(handle))
}

///|
fn Builder::name_expression(
  self : Builder,
  handle : @moonnaga.Handle,
  name : String,
) -> Unit {
  let interesting = match self.exprs.get(handle) {
    @moonnaga.Literal(_)
    | @moonnaga.ZeroValue(_)
    | @moonnaga.Constant(_)
    | @moonnaga.FunctionArgument(_)
    | @moonnaga.GlobalVariable(_)
    | @moonnaga.LocalVariable(_) => false
    _ => true
  }
  if interesting {
    self.named.push((handle.to_int(), name))
  }
}

///|
fn Builder::lower_local_var(
  self : Builder,
  name : String,
  ty : TypeExpr?,
  init : Expr?,
  space : String?,
  span : @moonnaga.Span,
  out : Array[@moonnaga.Statement],
) -> Unit raise Failed {
  let declared = match ty {
    Some(annotation) => self.resolve_type(annotation)
    None =>
      match init {
        Some(expr) => {
          let handle = self.lower_value(expr)
          self.concretize(self.type_of(handle))
        }
        None => fail("a `var` needs a type or an initialiser", span)
      }
  }
  let variable = self.locals.add({ name: Some(name), ty: declared, init: None, })
  self.bind(name, Local(variable, declared))
  match init {
    Some(expr) => {
      let value = self.lower_value(expr)
      self.coerce(value, declared)
      let reference = self.emit(
        @moonnaga.LocalVariable(variable),
        Reference(declared, @moonnaga.Function),
      )
      out.push(@moonnaga.Store({ pointer: reference, value, }))
    }
    None => ()
  }
  ignore(space)
}

///|
fn Builder::lower_local_const(
  self : Builder,
  name : String,
  ty : TypeExpr?,
  init : Expr,
) -> Unit raise Failed {
  let handle = self.lower_value(init)
  let bound_ty = match ty {
    Some(annotation) => {
      let target = self.resolve_type(annotation)
      self.coerce(handle, target)
      target
    }
    None => self.concretize(self.type_of(handle))
  }
  self.bind(name, Value(handle, bound_ty))
}
