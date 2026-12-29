// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Lowers a call: a type constructor, a function the module declares, or one of
/// the builtins the language predeclares.
fn Builder::lower_call(
  self : Builder,
  name : String,
  type_args : Array[TemplateArg],
  args : Array[Expr],
  span : @moonnaga.Span,
) -> @moonnaga.Handle raise Failed {
  match self.construct(name, type_args, args, span) {
    Some(handle) => return handle
    None => ()
  }
  if name == "bitcast" {
    if type_args.is_empty() {
      return fail("`bitcast` needs a target type", span)
    }
    return self.lower_bitcast(type_args, args[0], span)
  }
  match self.signatures.get(name) {
    Some(signature) => return self.call_function(name, signature, args, span)
    None => ()
  }
  self.call_builtin(name, args, span)
}

///|
fn Builder::call_function(
  self : Builder,
  name : String,
  signature : FnSignature,
  args : Array[Expr],
  span : @moonnaga.Span,
) -> @moonnaga.Handle raise Failed {
  if args.length() != signature.params.length() {
    return fail("`\{name}` takes \{signature.params.length()} arguments", span)
  }
  let lowered = []
  for index in 0..<args.length() {
    let value = self.lower_value(args[index])
    self.coerce(value, signature.params[index])
    lowered.push(value)
  }
  let result = match signature.result {
    Some(ty) =>
      Some(self.emit(@moonnaga.CallResult(signature.handle), Plain(ty)))
    None => None
  }
  self.emits.push(
    @moonnaga.Call({ function: signature.handle, arguments: lowered, result, }),
  )
  match result {
    Some(handle) => handle
    None =>
      self.emit(
        @moonnaga.ZeroValue(self.types.scalar_type(@moonnaga.boolean())),
        Plain(self.types.scalar_type(@moonnaga.boolean())),
      )
  }
}

///|
/// Whether a call names something whose only effect is a statement.
pub fn is_void_call(name : String) -> Bool {
  match name {
    "textureStore"
    | "atomicStore"
    | "workgroupBarrier"
    | "storageBarrier"
    | "textureBarrier" => true
    _ => false
  }
}

///|
fn scalar_by_name(name : String) -> @moonnaga.Scalar? {
  match name {
    "i32" => Some(@moonnaga.scalar_i32)
    "u32" => Some(@moonnaga.scalar_u32)
    "f32" => Some(@moonnaga.scalar_f32)
    "f64" => Some(@moonnaga.scalar_f64)
    "i64" => Some(@moonnaga.scalar_i64)
    "u64" => Some(@moonnaga.scalar_u64)
    "f16" => Some(@moonnaga.float(2))
    "bool" => Some(@moonnaga.boolean())
    _ => None
  }
}

///|
fn Builder::construct(
  self : Builder,
  name : String,
  type_args : Array[TemplateArg],
  args : Array[Expr],
  span : @moonnaga.Span,
) -> @moonnaga.Handle? raise Failed {
  match scalar_by_name(name) {
    Some(scalar) => {
      let ty = self.types.scalar_type(scalar)
      if args.is_empty() {
        return Some(self.zero_value(ty))
      }
      let value = self.lower_value(args[0])
      let source = self.shader().scalar_of(self.type_of(value))
      match source {
        Some(source) =>
          if source == scalar {
            Some(value)
          } else {
            Some(
              self.emit(
                @moonnaga.As({
                  expr: value,
                  kind: scalar.kind,
                  convert: Some(scalar.width),
                }),
                Plain(ty),
              ),
            )
          }
        None => Some(value)
      }
    }
    None =>
      if name == "vec2f" ||
        name == "vec3f" ||
        name == "vec4f" ||
        name == "vec2i" ||
        name == "vec3i" ||
        name == "vec4i" ||
        name == "vec2u" ||
        name == "vec3u" ||
        name == "vec4u" {
        let size = match name {
          "vec2f" | "vec2i" | "vec2u" => @moonnaga.Bi
          "vec3f" | "vec3i" | "vec3u" => @moonnaga.Tri
          _ => @moonnaga.Quad
        }
        Some(
          self.vector_constructor(
            size,
            [Type(Named("f32", [], @moonnaga.Span::new(0, 0)))],
            args,
            span,
          ),
        )
      } else if name == "vec2" || name == "vec3" || name == "vec4" {
        let size = match name {
          "vec2" => @moonnaga.Bi
          "vec3" => @moonnaga.Tri
          _ => @moonnaga.Quad
        }
        Some(self.vector_constructor(size, type_args, args, span))
      } else if name == "mat2x2" ||
        name == "mat2x3" ||
        name == "mat2x4" ||
        name == "mat3x2" ||
        name == "mat3x3" ||
        name == "mat3x4" ||
        name == "mat4x2" ||
        name == "mat4x3" ||
        name == "mat4x4" {
        Some(self.matrix_constructor(name, type_args, args, span))
      } else if name == "array" {
        Some(self.array_constructor(type_args, args, span))
      } else {
        match self.types.lookup(name) {
          Some(handle) =>
            match self.shader().type_inner(handle) {
              Struct(_) =>
                Some(self.struct_constructor(name, handle, args, span))
              _ => None
            }
          None => None
        }
      }
  }
}

///|
fn Builder::vector_constructor(
  self : Builder,
  size : @moonnaga.VectorSize,
  type_args : Array[TemplateArg],
  args : Array[Expr],
  span : @moonnaga.Span,
) -> @moonnaga.Handle raise Failed {
  let wanted = size.to_int()
  let component_handles = []
  for arg in args {
    component_handles.push(self.lower_value(arg))
  }
  let scalar = if type_args.is_empty() {
    let mut scalar = @moonnaga.scalar_i32
    for handle in component_handles {
      match self.shader().scalar_of(self.type_of(handle)) {
        Some(found) => scalar = found
        None => ()
      }
    }
    scalar
  } else {
    match type_args[0] {
      Type(expr) =>
        match self.shader().type_inner(self.resolve_type(expr)) {
          Scalar(scalar) => scalar
          _ => fail("a vector takes a scalar type", span)
        }
      Expr(_) => fail("a vector takes a scalar type", span)
    }
  }
  let ty = self.types.vector_type(size, scalar)
  let scalar_ty = self.types.scalar_type(scalar)
  if component_handles.is_empty() {
    return self.zero_value(ty)
  }
  if component_handles.length() == 1 {
    let only = component_handles[0]
    self.coerce(only, scalar_ty)
    return self.emit(@moonnaga.Splat({ size, value: only, }), Plain(ty))
  }
  let components = []
  let mut total = 0
  for handle in component_handles {
    let count = match self.shader().components_of(self.type_of(handle)) {
      Some(count) => count
      None => 1
    }
    total = total + count
    match self.shader().type_inner(self.type_of(handle)) {
      Scalar(_) => self.coerce(handle, scalar_ty)
      _ => ()
    }
    components.push(handle)
  }
  if total != wanted {
    return fail("a `vec\{wanted}` needs \{wanted} components", span)
  }
  self.emit(@moonnaga.Compose({ ty, components, }), Plain(ty))
}
