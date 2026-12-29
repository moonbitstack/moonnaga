// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
fn Builder::matrix_constructor(
  self : Builder,
  name : String,
  type_args : Array[TemplateArg],
  args : Array[Expr],
  span : @moonnaga.Span,
) -> @moonnaga.Handle raise Failed {
  let letters = name.to_array()
  let columns = match
    @moonnaga.VectorSize::from_int(letters[3].to_int() - '0'.to_int()) {
    Some(size) => size
    None => fail("bad matrix name", span)
  }
  let rows = match
    @moonnaga.VectorSize::from_int(letters[5].to_int() - '0'.to_int()) {
    Some(size) => size
    None => fail("bad matrix name", span)
  }
  let scalar = if type_args.is_empty() {
    @moonnaga.scalar_f32
  } else {
    match type_args[0] {
      Type(expr) =>
        match self.shader().type_inner(self.resolve_type(expr)) {
          Scalar(scalar) => scalar
          _ => fail("a matrix takes a scalar type", span)
        }
      Expr(_) => fail("a matrix takes a scalar type", span)
    }
  }
  let ty = self.types.matrix_type(columns, rows, scalar)
  if args.is_empty() {
    return self.zero_value(ty)
  }
  let column_ty = self.types.vector_type(rows, scalar)
  let column_scalar = self.types.scalar_type(scalar)
  let lowered = []
  for arg in args {
    lowered.push(self.lower_value(arg))
  }
  let components = []
  if lowered.length() == 1 &&
    self.shader().components_of(self.type_of(lowered[0])) == Some(1) {
    self.coerce(lowered[0], column_scalar)
    for _ in 0..<columns.to_int() {
      components.push(
        self.emit(
          @moonnaga.Splat({ size: rows, value: lowered[0], }),
          Plain(column_ty),
        ),
      )
    }
  } else if lowered.length() == columns.to_int() {
    for handle in lowered {
      self.coerce(handle, column_ty)
      components.push(handle)
    }
  } else {
    let mut index = 0
    let scalars = lowered.length()
    let needed = columns.to_int() * rows.to_int()
    if scalars != needed {
      return fail("a matrix needs its columns or its scalars", span)
    }
    while index < scalars {
      let parts = []
      for offset in 0..<rows.to_int() {
        let handle = lowered[index + offset]
        self.coerce(handle, column_scalar)
        parts.push(handle)
      }
      components.push(
        self.emit(
          @moonnaga.Compose({ ty: column_ty, components: parts, }),
          Plain(column_ty),
        ),
      )
      index = index + rows.to_int()
    }
  }
  self.emit(@moonnaga.Compose({ ty, components, }), Plain(ty))
}

///|
fn Builder::array_constructor(
  self : Builder,
  type_args : Array[TemplateArg],
  args : Array[Expr],
  span : @moonnaga.Span,
) -> @moonnaga.Handle raise Failed {
  let mut element = None
  for arg in type_args {
    match arg {
      Type(expr) => element = Some(self.resolve_type(expr))
      Expr(_) => ()
    }
  }
  let lowered = []
  for arg in args {
    lowered.push(self.lower_value(arg))
  }
  let element = match element {
    Some(handle) => handle
    None =>
      if lowered.is_empty() {
        return fail("an array construct needs its elements", span)
      } else {
        self.type_of(lowered[0])
      }
  }
  for handle in lowered {
    self.coerce(handle, element)
  }
  let size = match type_args.length() {
    2 =>
      match type_args[1] {
        Expr(expr) => @moonnaga.Fixed(self.const_int(expr))
        Type(_) => @moonnaga.Fixed(lowered.length())
      }
    _ => @moonnaga.Fixed(lowered.length())
  }
  let ty = self.types.array_type(element, size)
  if lowered.is_empty() {
    return self.zero_value(ty)
  }
  match size {
    @moonnaga.Fixed(count) =>
      if count != lowered.length() {
        return fail("the array has \{count} elements", span)
      }
    _ => ()
  }
  self.emit(@moonnaga.Compose({ ty, components: lowered, }), Plain(ty))
}

///|
fn Builder::struct_constructor(
  self : Builder,
  name : String,
  ty : @moonnaga.Handle,
  args : Array[Expr],
  span : @moonnaga.Span,
) -> @moonnaga.Handle raise Failed {
  let structure = match self.shader().type_inner(ty) {
    Struct(structure) => structure
    _ => fail("`\{name}` is not a struct", span)
  }
  if args.is_empty() {
    return self.zero_value(ty)
  }
  if args.length() != structure.members.length() {
    return fail("`\{name}` has \{structure.members.length()} members", span)
  }
  let components = []
  for index in 0..<args.length() {
    let value = self.lower_value(args[index])
    self.coerce(value, structure.members[index].ty)
    components.push(value)
  }
  self.emit(@moonnaga.Compose({ ty, components, }), Plain(ty))
}

///|
fn Builder::lower_bitcast(
  self : Builder,
  type_args : Array[TemplateArg],
  inner : Expr,
  span : @moonnaga.Span,
) -> @moonnaga.Handle raise Failed {
  if type_args.is_empty() {
    return fail("`bitcast` needs a target type", span)
  }
  let target = self.resolve_type_arg(type_args[0], span)
  let value = self.lower_value(inner)
  self.emit(
    @moonnaga.As({ expr: value, kind: @moonnaga.Sint, convert: None, }),
    Plain(target),
  )
}
