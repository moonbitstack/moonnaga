// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// The type an expression of the function being written has.
fn Writer::expr_type(
  self : Writer,
  handle : @moonnaga.Handle,
) -> @moonnaga.Handle raise SpvError {
  let function = match self.current {
    Some(function) => function
    None => unsupported("an expression outside a function")
  }
  let index = handle.to_int()
  if index < 0 || index >= function.expr_types.length() {
    return unsupported("an expression with no type")
  }
  function.expr_types[index]
}

///|
/// Whether the expression names a place rather than a value.
fn Writer::is_pointer(self : Writer, handle : @moonnaga.Handle) -> Bool {
  match self.current {
    Some(function) => {
      let index = handle.to_int()
      if index >= 0 && index < function.expr_spaces.length() {
        match function.expr_spaces[index] {
          Some(_) => true
          None => false
        }
      } else {
        false
      }
    }
    None => false
  }
}

///|
fn Writer::expression(
  self : Writer,
  handle : @moonnaga.Handle,
) -> Word raise SpvError {
  match self.expr_ids.get(handle.to_int()) {
    Some(id) => return id
    None => ()
  }
  let function = match self.current {
    Some(function) => function
    None => unsupported("an expression outside a function")
  }
  let expr = function.expressions.get(handle)
  let ty = self.expr_type(handle)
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
    @moonnaga.Constant(constant) => {
      let entry = self.shader.constants.get(constant)
      self.const_word(entry.init, entry.ty)
    }
    @moonnaga.ZeroValue(zero_type) =>
      self.builder.emit_result(op_constant_null, self.type_word(zero_type), [])
    @moonnaga.Compose(compose) => {
      let components = []
      for component in compose.components {
        components.push(self.expression(component))
      }
      self.builder.emit_result(
        op_composite_construct,
        self.type_word(compose.ty),
        components,
      )
    }
    @moonnaga.Splat(splat) => {
      let value = self.expression(splat.value)
      let components = []
      for _ in 0..<splat.size.to_int() {
        components.push(value)
      }
      self.builder.emit_result(
        op_composite_construct,
        self.type_word(ty),
        components,
      )
    }
    @moonnaga.Swizzle(swizzle) => {
      let vector = self.expression(swizzle.vector)
      let components = []
      for component in swizzle.pattern {
        components.push(component.to_int().reinterpret_as_uint())
      }
      self.builder.emit_result(
        op_vector_shuffle,
        self.type_word(ty),
        [vector, vector] + components,
      )
    }
    @moonnaga.Access(access) =>
      self.access_chain(
        access.base,
        Some(self.expression(access.index)),
        access.index,
      )
    @moonnaga.AccessIndex(access) =>
      self.access_chain(access.base, None, @moonnaga.Handle::new(access.index))
    @moonnaga.Load(pointer) => {
      let pointer_id = self.expression(pointer)
      self.builder.emit_result(op_load, self.type_word(ty), [pointer_id])
    }
    @moonnaga.FunctionArgument(index) => {
      let id = self.argument_ids[index.to_int()]
      if self.interface_loads.is_empty() {
        id
      } else {
        self.builder.emit_result(op_load, self.type_word(ty), [id])
      }
    }
    @moonnaga.GlobalVariable(global) => {
      let id = self.global_id(global)
      match self.wrapped.get(global.to_int()) {
        Some(_) => {
          let pointer = self.builder.emit_typed(op_type_pointer, [
            self.storage_class(self.global_space(global)),
            self.type_word(ty),
          ])
          let zero = self.uint_constant(0)
          self.builder.emit_result(op_access_chain, pointer, [id, zero])
        }
        None => id
      }
    }
    @moonnaga.LocalVariable(slot) =>
      self.local_ids.get(slot.to_int()).unwrap_or(0)
    @moonnaga.Binary(binary) => self.binary(binary, ty)
    @moonnaga.Unary(unary) => self.unary(unary, ty)
    @moonnaga.Select(select) => {
      let condition = self.expression(select.condition)
      let accept = self.expression(select.accept)
      let reject = self.expression(select.reject)
      self.builder.emit_result(op_select, self.type_word(ty), [
        condition, accept, reject,
      ])
    }
    @moonnaga.Math(math) => self.math_call(math, ty)
    @moonnaga.As(convert) => self.convert(convert, ty)
    @moonnaga.Subgroup(sg) => self.emit_subgroup(sg, ty)
    @moonnaga.CallResult(function_handle) =>
      self.builder.emit_result(op_function_call, self.type_word(ty), [
        self.function_id(function_handle),
      ])
    @moonnaga.Relational(relational) => {
      let argument = self.expression(relational.argument)
      let opcode = match relational.fun {
        @moonnaga.All => op_all
        @moonnaga.Any => op_any
        _ => unsupported("`isNan` and `isInf` in SPIR-V")
      }
      self.builder.emit_result(opcode, self.type_word(ty), [argument])
    }
    @moonnaga.ImageQuery(query) => {
      let image = self.expression(query.image)
      let uv = self.uint_constant(0)
      self.builder.emit_result(op_image_query_size_lod, self.type_word(ty), [
        image, uv,
      ])
    }
    @moonnaga.ImageLoad(load) => {
      let image = self.expression(load.image)
      let coordinate = self.expression(load.coordinate)
      self.builder.emit_result(op_image_fetch, self.type_word(ty), [
        image, coordinate,
      ])
    }
    @moonnaga.ImageSample(sample) => {
      let image = self.expression(sample.image)
      let sampler = self.expression(sample.sampler)
      let sampled = self.builder.emit_result(
        op_sampled_image,
        self.type_word(self.sampled_image_type(ty)),
        [image, sampler],
      )
      let coordinate = self.expression(sample.coordinate)
      self.builder.emit_result(
        op_image_sample_implicit_lod,
        self.type_word(ty),
        [sampled, coordinate],
      )
    }
    @moonnaga.Derivative(_) => unsupported("a derivative in SPIR-V")
    @moonnaga.ArrayLength(_) => unsupported("`arrayLength` in SPIR-V")
    @moonnaga.AtomicResult(_) => unsupported("an atomic_op result in SPIR-V")
    @moonnaga.WorkGroupUniformLoadResult(_) =>
      unsupported("a workgroup uniform load in SPIR-V")
    @moonnaga.Override(_) => unsupported("a pipeline constant in SPIR-V")
  }
  self.expr_ids[handle.to_int()] = id
  id
}
