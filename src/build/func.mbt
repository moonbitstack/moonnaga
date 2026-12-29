// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Typed builder for a function or entry-point body inside a `ModuleBuilder`.
struct FunctionBuilder {
  shader : @moonnaga.Module
  mod_builder : ModuleBuilder
  func : @moonnaga.Function
  mut stmts : Array[@moonnaga.Statement]
}

///|
fn FunctionBuilder::new(
  shader : @moonnaga.Module,
  mod_builder : ModuleBuilder,
) -> FunctionBuilder {
  let func = @moonnaga.Function::new()
  { shader, mod_builder, func, stmts: func.body, }
}

///|
fn FunctionBuilder::emit(
  self : FunctionBuilder,
  expr : @moonnaga.Expression,
  ty : @moonnaga.Handle,
  space : @moonnaga.AddressSpace?,
) -> @moonnaga.Handle {
  let h = self.func.expressions.add(expr)
  self.func.expr_types.push(ty)
  self.func.expr_spaces.push(space)
  self.stmts.push(@moonnaga.Emit(h))
  h
}

///|
/// Append a `@builtin(...)` parameter and return its `FunctionArgument` handle.
pub fn FunctionBuilder::add_builtin_arg(
  self : FunctionBuilder,
  name : String,
  ty : @moonnaga.Handle,
  builtin : @moonnaga.BuiltIn,
) -> @moonnaga.Handle {
  let idx = self.func.arguments.length()
  self.func.arguments.push({
    name: Some(name),
    ty,
    binding: Some(@moonnaga.BuiltIn(builtin)),
    interpolate: None,
  })
  self.emit(@moonnaga.FunctionArgument(idx), ty, None)
}

///|
/// Emit an `f32` literal expression.
pub fn FunctionBuilder::const_f32(
  self : FunctionBuilder,
  v : Float,
) -> @moonnaga.Handle {
  self.emit(
    @moonnaga.Literal(@moonnaga.F32(v)),
    self.mod_builder.ty_f32(),
    None,
  )
}

///|
/// Emit an `f16` literal expression.
pub fn FunctionBuilder::const_f16(
  self : FunctionBuilder,
  v : Double,
) -> @moonnaga.Handle {
  self.emit(
    @moonnaga.Literal(@moonnaga.F16(@fp.F16::of_f64(v))),
    self.mod_builder.ty_f16(),
    None,
  )
}

///|
/// Emit an `i32` literal expression.
pub fn FunctionBuilder::const_i32(
  self : FunctionBuilder,
  v : Int32,
) -> @moonnaga.Handle {
  self.emit(
    @moonnaga.Literal(@moonnaga.I32(v)),
    self.mod_builder.ty_i32(),
    None,
  )
}

///|
/// Emit a `u32` literal expression.
pub fn FunctionBuilder::const_u32(
  self : FunctionBuilder,
  v : UInt32,
) -> @moonnaga.Handle {
  self.emit(
    @moonnaga.Literal(@moonnaga.U32(v)),
    self.mod_builder.ty_u32(),
    None,
  )
}

///|
/// Emit a `bool` literal expression.
pub fn FunctionBuilder::const_bool(
  self : FunctionBuilder,
  v : Bool,
) -> @moonnaga.Handle {
  self.emit(
    @moonnaga.Literal(@moonnaga.Bool(v)),
    self.mod_builder.ty_bool(),
    None,
  )
}

///|
/// Reference a module-level global variable as a pointer expression.
pub fn FunctionBuilder::global_ptr(
  self : FunctionBuilder,
  global : @moonnaga.Handle,
) -> @moonnaga.Handle {
  let g = self.shader.global_variables.get(global)
  self.emit(@moonnaga.GlobalVariable(global), g.ty, Some(g.space))
}

///|
/// Declare a mutable `var` local variable and return its pointer handle.
pub fn FunctionBuilder::local_var(
  self : FunctionBuilder,
  name : String,
  ty : @moonnaga.Handle,
  init? : @moonnaga.Handle,
) -> @moonnaga.Handle {
  let slot = self.func.local_variables.add({ name: Some(name), ty, init, })
  self.emit(@moonnaga.LocalVariable(slot), ty, Some(@moonnaga.Function))
}

///|
fn FunctionBuilder::index_elem_type(
  self : FunctionBuilder,
  base_expr : @moonnaga.Handle,
  static_index : Int32,
) -> (@moonnaga.Handle, @moonnaga.AddressSpace?) {
  let idx = base_expr.to_int()
  let base_ty = self.func.expr_types[idx]
  let space = self.func.expr_spaces[idx]
  let deref_ty = match self.shader.types.get(base_ty).inner {
    @moonnaga.Pointer(p) => p.base
    _ => base_ty
  }
  let elem_ty = match self.shader.types.get(deref_ty).inner {
    @moonnaga.Array(a) => a.base
    @moonnaga.Vector(v) =>
      self.shader.types.add({ name: None, inner: @moonnaga.Scalar(v.scalar), })
    @moonnaga.Struct(s) => s.members[static_index].ty
    _ => deref_ty
  }
  (elem_ty, space)
}

///|
/// Dynamic index access `base[index]`.
pub fn FunctionBuilder::access(
  self : FunctionBuilder,
  base : @moonnaga.Handle,
  index : @moonnaga.Handle,
) -> @moonnaga.Handle {
  let (elem_ty, space) = self.index_elem_type(base, 0)
  self.emit(@moonnaga.Access({ base, index, }), elem_ty, space)
}

///|
/// Constant index or struct field access `base[index]`.
pub fn FunctionBuilder::access_index(
  self : FunctionBuilder,
  base : @moonnaga.Handle,
  index : Int32,
) -> @moonnaga.Handle {
  let (elem_ty, space) = self.index_elem_type(base, index)
  self.emit(@moonnaga.AccessIndex({ base, index, }), elem_ty, space)
}

///|
/// Load a value from a pointer expression.
pub fn FunctionBuilder::load(
  self : FunctionBuilder,
  pointer : @moonnaga.Handle,
) -> @moonnaga.Handle {
  let pty = self.func.expr_types[pointer.to_int()]
  let val_ty = match self.shader.types.get(pty).inner {
    @moonnaga.Pointer(p) => p.base
    _ => pty
  }
  self.emit(@moonnaga.Load(pointer), val_ty, None)
}

///|
/// Emit a store statement `*pointer = value`.
pub fn FunctionBuilder::store(
  self : FunctionBuilder,
  pointer : @moonnaga.Handle,
  value : @moonnaga.Handle,
) -> Unit {
  self.stmts.push(@moonnaga.Store({ pointer, value, }))
}

///|
/// Emit a composite value constructor `ty(components...)`.
pub fn FunctionBuilder::compose(
  self : FunctionBuilder,
  ty : @moonnaga.Handle,
  components : Array[@moonnaga.Handle],
) -> @moonnaga.Handle {
  self.emit(@moonnaga.Compose({ ty, components, }), ty, None)
}

///|
/// Emit a vector swizzle expression.
pub fn FunctionBuilder::swizzle(
  self : FunctionBuilder,
  vector : @moonnaga.Handle,
  pattern : Array[@moonnaga.SwizzleComponent],
) -> @moonnaga.Handle {
  let size = @moonnaga.VectorSize::from_int(pattern.length()).unwrap_or(
    @moonnaga.Bi,
  )
  let base_ty = self.func.expr_types[vector.to_int()]
  let scalar = self.shader.scalar_of(base_ty).unwrap_or(@moonnaga.scalar_f32)
  let out_ty = self.mod_builder.ty_vec(size, scalar)
  self.emit(@moonnaga.Swizzle({ size, vector, pattern, }), out_ty, None)
}

///|
/// Emit a binary arithmetic or comparison expression.
pub fn FunctionBuilder::binary(
  self : FunctionBuilder,
  op : @moonnaga.BinaryOperator,
  left : @moonnaga.Handle,
  right : @moonnaga.Handle,
) -> @moonnaga.Handle {
  let out_ty = match op {
    Equal
    | NotEqual
    | Less
    | LessEqual
    | Greater
    | GreaterEqual
    | LogicalAnd
    | LogicalOr => self.mod_builder.ty_bool()
    _ => self.func.expr_types[left.to_int()]
  }
  self.emit(@moonnaga.Binary({ op, left, right, }), out_ty, None)
}

///|
/// Emit a unary expression.
pub fn FunctionBuilder::unary(
  self : FunctionBuilder,
  op : @moonnaga.UnaryOperator,
  expr : @moonnaga.Handle,
) -> @moonnaga.Handle {
  let out_ty = self.func.expr_types[expr.to_int()]
  self.emit(@moonnaga.Unary({ op, expr, }), out_ty, None)
}

///|
/// Emit a built-in math function expression.
pub fn FunctionBuilder::math(
  self : FunctionBuilder,
  fun : @moonnaga.MathFunction,
  arg : @moonnaga.Handle,
  arg1? : @moonnaga.Handle,
  arg2? : @moonnaga.Handle,
) -> @moonnaga.Handle {
  let out_ty = self.func.expr_types[arg.to_int()]
  self.emit(@moonnaga.Math({ fun, arg, arg1, arg2, arg3: None, }), out_ty, None)
}

///|
/// Emit a scalar conversion `AsExpr` targeting `scalar`.
pub fn FunctionBuilder::cast(
  self : FunctionBuilder,
  expr : @moonnaga.Handle,
  scalar : @moonnaga.Scalar,
) -> @moonnaga.Handle {
  let out_ty = self.shader.types.add({
    name: None,
    inner: @moonnaga.Scalar(scalar),
  })
  self.emit(
    @moonnaga.As({ expr, kind: scalar.kind, convert: Some(scalar.width), }),
    out_ty,
    None,
  )
}

///|
/// Emit a `select(reject, accept, condition)` expression.
pub fn FunctionBuilder::select(
  self : FunctionBuilder,
  condition : @moonnaga.Handle,
  accept : @moonnaga.Handle,
  reject : @moonnaga.Handle,
) -> @moonnaga.Handle {
  let out_ty = self.func.expr_types[accept.to_int()]
  self.emit(@moonnaga.Select({ condition, accept, reject, }), out_ty, None)
}

///|
/// Emit a subgroup collective/shuffle/ballot expression.
pub fn FunctionBuilder::subgroup(
  self : FunctionBuilder,
  op : @moonnaga.SubgroupOperation,
  arg? : @moonnaga.Handle,
  arg2? : @moonnaga.Handle,
) -> @moonnaga.Handle {
  let out_ty = match op {
    SubgroupAll | SubgroupAny => self.mod_builder.ty_bool()
    Ballot => self.mod_builder.ty_vec(@moonnaga.Quad, @moonnaga.scalar_u32)
    _ => self.func.expr_types[arg.unwrap().to_int()]
  }
  self.emit(@moonnaga.Subgroup({ op, arg, arg2, }), out_ty, None)
}

///|
/// Emit a `workgroupBarrier()` statement.
pub fn FunctionBuilder::workgroup_barrier(self : FunctionBuilder) -> Unit {
  self.stmts.push(@moonnaga.ControlBarrier(@moonnaga.Workgroup))
}

///|
/// Emit a `subgroupBarrier()` statement.
pub fn FunctionBuilder::subgroup_barrier(self : FunctionBuilder) -> Unit {
  self.stmts.push(@moonnaga.ControlBarrier(@moonnaga.Subgroup))
}

///|
/// Emit an `if condition { accept } else { reject }` statement.
pub fn FunctionBuilder::if_then(
  self : FunctionBuilder,
  condition : @moonnaga.Handle,
  then_fn : (FunctionBuilder) -> Unit,
  else_fn? : (FunctionBuilder) -> Unit,
) -> Unit {
  let saved = self.stmts
  let accept : Array[@moonnaga.Statement] = []
  self.stmts = accept
  then_fn(self)
  let reject : Array[@moonnaga.Statement] = []
  match else_fn {
    Some(f) => {
      self.stmts = reject
      f(self)
    }
    None => ()
  }
  self.stmts = saved
  self.stmts.push(@moonnaga.If({ condition, accept, reject, }))
}

///|
/// Emit a structured `loop` with optional `continuing` block and `break_if`.
pub fn FunctionBuilder::loop_body(
  self : FunctionBuilder,
  body_fn : (FunctionBuilder) -> Unit,
  continuing_fn? : (FunctionBuilder) -> Unit,
  break_if? : @moonnaga.Handle,
) -> Unit {
  let saved = self.stmts
  let body : Array[@moonnaga.Statement] = []
  self.stmts = body
  body_fn(self)
  let continuing : Array[@moonnaga.Statement] = []
  if continuing_fn is Some(f) {
    self.stmts = continuing
    f(self)
  }
  self.stmts = saved
  self.stmts.push(@moonnaga.Loop({ body, continuing, break_if, }))
}

///|
/// Emit a `return;` statement.
pub fn FunctionBuilder::return_void(self : FunctionBuilder) -> Unit {
  self.stmts.push(@moonnaga.Return(None))
}

///|
/// Emit a `return value;` statement.
pub fn FunctionBuilder::return_val(
  self : FunctionBuilder,
  value : @moonnaga.Handle,
) -> Unit {
  self.stmts.push(@moonnaga.Return(Some(value)))
}
