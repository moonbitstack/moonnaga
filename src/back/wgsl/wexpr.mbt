// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// The writer's view of a function, which is what gives an expression its type.
pub(all) struct Frame {
  function : @moonnaga.Function
}

///|
fn Writer::frame_type(
  _self : Writer,
  frame : Frame,
  handle : @moonnaga.Handle,
) -> @moonnaga.Handle {
  let index = handle.to_int()
  if index >= 0 && index < frame.function.expr_types.length() {
    frame.function.expr_types[index]
  } else {
    { index: 0, }
  }
}

///|
fn Writer::expr_text(
  self : Writer,
  frame : Frame,
  handle : @moonnaga.Handle,
) -> String {
  match self.expr_names.get(handle.to_int()) {
    Some(name) => return name
    None => ()
  }
  match frame.function.expressions.get(handle) {
    @moonnaga.Literal(literal) => self.literal_text(literal)
    @moonnaga.Constant(constant) => self.const_name(constant)
    @moonnaga.Override(over) => self.shader.overrides.get(over).name
    @moonnaga.ZeroValue(ty) => self.type_text(ty) + "()"
    @moonnaga.Compose(compose) => {
      let parts = []
      for component in compose.components {
        parts.push(self.expr_text(frame, component))
      }
      self.type_text(compose.ty) + "(" + join_with(parts, ", ") + ")"
    }
    @moonnaga.Access(access) =>
      self.place_text(frame, access.base) +
      "[" +
      self.expr_text(frame, access.index) +
      "]"
    @moonnaga.AccessIndex(access) => {
      let base = self.place_text(frame, access.base)
      let container = self.frame_type(frame, access.base)
      match self.shader.type_inner(container) {
        @moonnaga.Struct(structure) =>
          if access.index >= 0 &&
            access.index.to_int() < structure.members.length() {
            base + "." + structure.members[access.index.to_int()].name
          } else {
            base + "[" + access.index.to_string() + "]"
          }
        @moonnaga.Vector(_) => base + "." + component_name(access.index)
        _ => base + "[" + access.index.to_string() + "]"
      }
    }
    @moonnaga.Splat(splat) => {
      let ty = self.frame_type(frame, handle)
      self.type_text(ty) + "(" + self.expr_text(frame, splat.value) + ")"
    }
    @moonnaga.Swizzle(swizzle) => {
      let parts = []
      for component in swizzle.pattern {
        parts.push(
          match component {
            @moonnaga.X => "x"
            @moonnaga.Y => "y"
            @moonnaga.Z => "z"
            @moonnaga.W => "w"
          },
        )
      }
      self.expr_text(frame, swizzle.vector) + "." + join_with(parts, "")
    }
    @moonnaga.FunctionArgument(index) => {
      let index = index.to_int()
      if index >= 0 && index < self.argument_names.length() {
        self.argument_names[index]
      } else {
        "arg" + index.to_string()
      }
    }
    @moonnaga.GlobalVariable(global) => self.global_name(global)
    @moonnaga.LocalVariable(slot) => self.local_name(slot)
    @moonnaga.Load(pointer) => self.place_text(frame, pointer)
    @moonnaga.ImageSample(sample) => self.image_sample_text(frame, sample)
    @moonnaga.ImageLoad(load) => self.image_load_text(frame, load)
    @moonnaga.ImageQuery(query) => {
      let name = match query.query {
        @moonnaga.Size => "textureDimensions"
        @moonnaga.NumLevels => "textureNumLevels"
        @moonnaga.NumLayers => "textureNumLayers"
        @moonnaga.NumSamples => "textureNumSamples"
      }
      name + "(" + self.expr_text(frame, query.image) + ")"
    }
    @moonnaga.Unary(unary) => {
      let operand = self.expr_text(frame, unary.expr)
      match unary.op {
        @moonnaga.Negate => "(-" + operand + ")"
        @moonnaga.LogicalNot => "(!" + operand + ")"
        @moonnaga.BitwiseNot => "(~" + operand + ")"
      }
    }
    @moonnaga.Binary(binary) =>
      "(" +
      self.expr_text(frame, binary.left) +
      " " +
      binary_text(binary.op) +
      " " +
      self.expr_text(frame, binary.right) +
      ")"
    @moonnaga.Select(select) =>
      "select(" +
      self.expr_text(frame, select.accept) +
      ", " +
      self.expr_text(frame, select.reject) +
      ", " +
      self.expr_text(frame, select.condition) +
      ")"
    @moonnaga.Derivative(derivative) => {
      let name = match (derivative.axis, derivative.ctrl) {
        (@moonnaga.X, @moonnaga.Coarse) => "dpdxCoarse"
        (@moonnaga.Y, @moonnaga.Coarse) => "dpdyCoarse"
        (@moonnaga.X, @moonnaga.Fine) => "dpdxFine"
        (@moonnaga.Y, @moonnaga.Fine) => "dpdyFine"
        (@moonnaga.X, _) => "dpdx"
        (@moonnaga.Y, _) => "dpdy"
        (@moonnaga.Width, _) => "fwidth"
      }
      name + "(" + self.expr_text(frame, derivative.expr) + ")"
    }
    @moonnaga.Relational(relational) => {
      let name = match relational.fun {
        @moonnaga.All => "all"
        @moonnaga.Any => "any"
        @moonnaga.IsNan => "isNan"
        @moonnaga.IsInf => "isInf"
      }
      name + "(" + self.expr_text(frame, relational.argument) + ")"
    }
    @moonnaga.Math(math) => self.math_text(frame, math)
    @moonnaga.As(convert) => {
      let target = self.frame_type(frame, handle)
      self.type_text(target) + "(" + self.expr_text(frame, convert.expr) + ")"
    }
    @moonnaga.Subgroup(sg) => self.subgroup_text(frame, sg)
    @moonnaga.CallResult(function) => self.function_name(function) + "()"
    @moonnaga.AtomicResult(_) => "_atomic"
    @moonnaga.WorkGroupUniformLoadResult(pointer) =>
      "workgroupUniformLoad(" + self.place_text(frame, pointer) + ")"
    @moonnaga.ArrayLength(pointer) =>
      "arrayLength(&" + self.place_text(frame, pointer) + ")"
  }
}

///|
/// An expression written where a place is wanted: the left side of a store, the
/// operand of a load, the base of a member access.
fn Writer::place_text(
  self : Writer,
  frame : Frame,
  handle : @moonnaga.Handle,
) -> String {
  match self.expr_names.get(handle.to_int()) {
    Some(name) => return name
    None => ()
  }
  match frame.function.expressions.get(handle) {
    @moonnaga.LocalVariable(slot) => self.local_name(slot)
    @moonnaga.GlobalVariable(global) => self.global_name(global)
    @moonnaga.FunctionArgument(index) => {
      let index = index.to_int()
      if index >= 0 && index < self.argument_names.length() {
        self.argument_names[index]
      } else {
        "arg" + index.to_string()
      }
    }
    @moonnaga.AccessIndex(access) => {
      let base = self.place_text(frame, access.base)
      let container = self.frame_type(frame, access.base)
      match self.shader.type_inner(container) {
        @moonnaga.Struct(structure) =>
          if access.index >= 0 &&
            access.index.to_int() < structure.members.length() {
            base + "." + structure.members[access.index.to_int()].name
          } else {
            base + "[" + access.index.to_string() + "]"
          }
        _ => base + "[" + access.index.to_string() + "]"
      }
    }
    @moonnaga.Access(access) =>
      self.place_text(frame, access.base) +
      "[" +
      self.expr_text(frame, access.index) +
      "]"
    @moonnaga.Load(pointer) => self.place_text(frame, pointer)
    @moonnaga.Swizzle(_swizzle) => self.expr_text(frame, handle)
    _ => self.expr_text(frame, handle)
  }
}

///|
fn Writer::const_name(self : Writer, handle : @moonnaga.Handle) -> String {
  match self.const_names.get(handle.to_int()) {
    Some(name) => name
    None => "const" + handle.to_int().to_string()
  }
}

///|
fn Writer::global_name(self : Writer, handle : @moonnaga.Handle) -> String {
  match self.global_names.get(handle.to_int()) {
    Some(name) => name
    None => "global" + handle.to_int().to_string()
  }
}

///|
fn Writer::function_name(self : Writer, handle : @moonnaga.Handle) -> String {
  match self.function_names.get(handle.to_int()) {
    Some(name) => name
    None => "func" + handle.to_int().to_string()
  }
}

///|
fn Writer::local_name(self : Writer, handle : @moonnaga.Handle) -> String {
  match self.local_names.get(handle.to_int()) {
    Some(name) => name
    None => "slot" + handle.to_int().to_string()
  }
}

///|
fn binary_text(op : @moonnaga.BinaryOperator) -> String {
  match op {
    @moonnaga.Add => "+"
    @moonnaga.Subtract => "-"
    @moonnaga.Multiply => "*"
    @moonnaga.Divide => "/"
    @moonnaga.Modulo => "%"
    @moonnaga.Equal => "=="
    @moonnaga.NotEqual => "!="
    @moonnaga.Less => "<"
    @moonnaga.LessEqual => "<="
    @moonnaga.Greater => ">"
    @moonnaga.GreaterEqual => ">="
    @moonnaga.And => "&"
    @moonnaga.ExclusiveOr => "^"
    @moonnaga.InclusiveOr => "|"
    @moonnaga.LogicalAnd => "&&"
    @moonnaga.LogicalOr => "||"
    @moonnaga.ShiftLeft => "<<"
    @moonnaga.ShiftRight => ">>"
  }
}

///|
/// The swizzle letter of a vector component.
fn component_name(index : Int32) -> String {
  match index {
    0 => "x"
    1 => "y"
    2 => "z"
    3 => "w"
    _ => index.to_string()
  }
}
