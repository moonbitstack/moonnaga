// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// An unsigned 32-bit constant, which array lengths and sizes need.
fn Writer::uint_constant(self : Writer, value : Word) -> Word raise SpvError {
  let ty = self.uint_type()
  self.builder.emit_result(op_constant, ty, [value])
}

///|
/// The module's own `u32`, so an index constant shares one type with the shader
/// instead of declaring a second integer of the same shape.
fn Writer::uint_type(self : Writer) -> Word raise SpvError {
  for index in 0..<self.shader.types.len() {
    let handle = @moonnaga.Handle::new(index)
    match self.shader.types.get(handle).inner {
      @moonnaga.Scalar(scalar) =>
        if scalar.kind == @moonnaga.Uint && scalar.width == 4 {
          return self.type_word(handle)
        }
      _ => ()
    }
  }
  if self.uint_id == 0 {
    self.uint_id = self.builder.emit_typed(op_type_int, [32U, 0U])
  }
  self.uint_id
}

///|
/// The id of a literal or of a constant expression.
fn Writer::const_word(
  self : Writer,
  handle : @moonnaga.Handle,
  ty : @moonnaga.Handle,
) -> Word raise SpvError {
  match self.const_ids.get(handle.to_int()) {
    Some(id) => return id
    None => ()
  }
  let expr = self.shader.const_expressions.get(handle)
  let id = match expr {
    @moonnaga.Literal(literal) => {
      let type_id = self.type_word(ty)
      match literal {
        @moonnaga.Bool(value) =>
          self.builder.emit_result(
            if value {
              op_constant_true
            } else {
              op_constant_false
            },
            type_id,
            [],
          )
        @moonnaga.I32(value) =>
          self.builder.emit_result(op_constant, type_id, [
            value.reinterpret_as_uint(),
          ])
        @moonnaga.U32(value) =>
          self.builder.emit_result(op_constant, type_id, [value])
        @moonnaga.I64(value) =>
          self.builder.emit_result(op_constant, type_id, [
            low_word(value.reinterpret_as_uint64()),
            high_word(value.reinterpret_as_uint64()),
          ])
        @moonnaga.U64(value) =>
          self.builder.emit_result(op_constant, type_id, [
            low_word(value),
            high_word(value),
          ])
        @moonnaga.F32(value) =>
          self.builder.emit_result(op_constant, type_id, [
            value.reinterpret_as_uint(),
          ])
        @moonnaga.F16(value) =>
          self.builder.emit_result(op_constant, type_id, [value.to_bits()])
        @moonnaga.F64(value) => {
          let bits = value.reinterpret_as_uint64()
          self.builder.emit_result(op_constant, type_id, [
            low_word(bits),
            high_word(bits),
          ])
        }
        @moonnaga.AbstractInt(value) =>
          self.builder.emit_result(op_constant, type_id, [
            low_word(value.reinterpret_as_uint64()),
          ])
        @moonnaga.AbstractFloat(value) => {
          let bits = value.reinterpret_as_uint64()
          self.builder.emit_result(op_constant, type_id, [
            low_word(bits),
            high_word(bits),
          ])
        }
      }
    }
    @moonnaga.ZeroValue(zero_type) =>
      self.builder.emit_result(op_constant_null, self.type_word(zero_type), [])
    @moonnaga.Compose(compose) => {
      let components = []
      for component in compose.components {
        let component_type = match self.shader.types.get(compose.ty).inner {
          @moonnaga.Vector(vector) =>
            self.vector_scalar_handle(compose.ty, vector.scalar)
          @moonnaga.Array(array) => array.base
          @moonnaga.Struct(structure) =>
            structure.members[components.length()].ty
          @moonnaga.Matrix(matrix) =>
            self.vector_handle(matrix.rows, matrix.scalar)
          _ => compose.ty
        }
        components.push(self.const_word(component, component_type))
      }
      self.builder.emit_result(
        op_constant_composite,
        self.type_word(compose.ty),
        components,
      )
    }
    @moonnaga.Constant(constant) => {
      let entry = self.shader.constants.get(constant)
      self.const_word(entry.init, entry.ty)
    }
    _ => unsupported("a constant expression this build cannot fold")
  }
  self.const_ids[handle.to_int()] = id
  id
}

///|
fn Writer::vector_scalar_handle(
  self : Writer,
  _vector : @moonnaga.Handle,
  scalar : @moonnaga.Scalar,
) -> @moonnaga.Handle raise SpvError {
  for index in 0..<self.shader.types.len() {
    let handle = @moonnaga.Handle::new(index)
    match self.shader.types.get(handle).inner {
      @moonnaga.Scalar(found) => if found == scalar { return handle }
      _ => ()
    }
  }
  unsupported("a scalar type the shader never declared")
}

///|
fn Writer::global_id(self : Writer, handle : @moonnaga.Handle) -> Word {
  match self.global_ids.get(handle.to_int()) {
    Some(id) => id
    None => 0
  }
}

///|
fn Writer::write_globals(self : Writer) -> Unit raise SpvError {
  for index in 0..<self.shader.global_variables.len() {
    let handle = @moonnaga.Handle::new(index)
    let global = self.shader.global_variables.get(handle)
    let base = self.type_word(global.ty)
    let base = match global.space {
      @moonnaga.Storage(_) | @moonnaga.Uniform =>
        match self.shader.type_inner(global.ty) {
          @moonnaga.Struct(_) => base
          _ => {
            let wrapper = self.builder.emit_typed(op_type_struct, [base])
            self.builder.emit(op_decorate, [wrapper, decoration_block])
            self.builder.emit(op_member_decorate, [wrapper, 0U, 35U, 0U])
            self.wrapped[index] = wrapper
            wrapper
          }
        }
      _ => base
    }
    let class_ = self.storage_class(global.space)
    let pointer = self.builder.emit_typed(op_type_pointer, [class_, base])
    let id = self.global_ids.get(index).unwrap_or(0)
    ignore(self.builder.emit_result_with_id(op_variable, id, pointer, [class_]))
    let name = match global.name {
      Some(name) => name
      None => "global" + index.to_string()
    }
    self.builder.emit(op_name, [id] + string_words(name))
  }
}

///|
fn Writer::write_decorations_for_globals(self : Writer) -> Unit {
  for index in 0..<self.shader.global_variables.len() {
    let global = self.shader.global_variables.get(@moonnaga.Handle::new(index))
    let id = self.global_ids.get(index).unwrap_or(0)
    match global.binding {
      Some(binding) => {
        self.builder.emit(op_decorate, [
          id,
          decoration_descriptor_set,
          binding.group.reinterpret_as_uint(),
        ])
        self.builder.emit(op_decorate, [
          id,
          decoration_binding,
          binding.binding.reinterpret_as_uint(),
        ])
      }
      None => ()
    }
  }
}

///|
/// The low 32 bits of a 64-bit word, which is how a 64-bit constant is written.
fn low_word(value : UInt64) -> Word {
  (value & 0xFFFFFFFFUL).to_uint()
}

///|
/// The high 32 bits of a 64-bit word.
fn high_word(value : UInt64) -> Word {
  (value >> 32).to_uint()
}
