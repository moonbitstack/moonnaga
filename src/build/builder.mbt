// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Typed imperative IR builder for `@moonnaga.Module`, eliminating manual WGSL
/// string concatenation in kernel compilers such as `moontile/wgpu`.
pub struct ModuleBuilder {
  priv shader : @moonnaga.Module
  priv type_cache : Map[String, @moonnaga.Handle]
}

///|
/// Create a new empty `ModuleBuilder`.
pub fn ModuleBuilder::new() -> ModuleBuilder {
  { shader: @moonnaga.Module::new(), type_cache: Map([]), }
}

///|
fn ModuleBuilder::intern_type(
  self : ModuleBuilder,
  key : String,
  name : String?,
  inner : @moonnaga.TypeInner,
) -> @moonnaga.Handle {
  match self.type_cache.get(key) {
    Some(h) => h
    None => {
      let h = self.shader.types.add({ name, inner, })
      self.type_cache[key] = h
      h
    }
  }
}

///|
/// Intern and return the 32-bit float scalar type (`f32`).
pub fn ModuleBuilder::ty_f32(self : ModuleBuilder) -> @moonnaga.Handle {
  self.intern_type("f32", None, @moonnaga.Scalar(@moonnaga.scalar_f32))
}

///|
/// Intern and return the 16-bit float scalar type (`f16`).
pub fn ModuleBuilder::ty_f16(self : ModuleBuilder) -> @moonnaga.Handle {
  self.intern_type("f16", None, @moonnaga.Scalar(@moonnaga.scalar_f16))
}

///|
/// Intern and return the 32-bit signed integer scalar type (`i32`).
pub fn ModuleBuilder::ty_i32(self : ModuleBuilder) -> @moonnaga.Handle {
  self.intern_type("i32", None, @moonnaga.Scalar(@moonnaga.scalar_i32))
}

///|
/// Intern and return the 32-bit unsigned integer scalar type (`u32`).
pub fn ModuleBuilder::ty_u32(self : ModuleBuilder) -> @moonnaga.Handle {
  self.intern_type("u32", None, @moonnaga.Scalar(@moonnaga.scalar_u32))
}

///|
/// Intern and return the boolean scalar type (`bool`).
pub fn ModuleBuilder::ty_bool(self : ModuleBuilder) -> @moonnaga.Handle {
  self.intern_type("bool", None, @moonnaga.Scalar(@moonnaga.scalar_bool))
}

///|
/// Intern and return a vector type `vec<size><<scalar>>`.
pub fn ModuleBuilder::ty_vec(
  self : ModuleBuilder,
  size : @moonnaga.VectorSize,
  scalar : @moonnaga.Scalar,
) -> @moonnaga.Handle {
  let sk = match scalar.kind {
    Sint => "i"
    Uint => "u"
    Float => "f"
    Bool => "b"
    AbstractInt => "ai"
    AbstractFloat => "af"
  }
  let sz = size.to_int()
  self.intern_type(
    "vec\{sz}_\{sk}\{scalar.width}",
    None,
    @moonnaga.Vector({ size, scalar, }),
  )
}

///|
/// Intern and return an array type with explicit element `stride` in bytes.
pub fn ModuleBuilder::ty_array(
  self : ModuleBuilder,
  base : @moonnaga.Handle,
  count? : Int32,
  stride~ : Int32,
) -> @moonnaga.Handle {
  let size : @moonnaga.ArraySize = match count {
    Some(n) => @moonnaga.Fixed(n)
    None => @moonnaga.Dynamic
  }
  let ckey = match count {
    Some(n) => n.to_string()
    None => "dyn"
  }
  self.intern_type(
    "arr_\{base.to_int()}_\{ckey}_\{stride}",
    None,
    @moonnaga.Array({ base, size, stride, }),
  )
}

///|
/// Declare a struct type with `(name, ty, offset)` fields.
pub fn ModuleBuilder::ty_struct(
  self : ModuleBuilder,
  name : String,
  fields : Array[(String, @moonnaga.Handle, Int32)],
  span~ : Int32,
) -> @moonnaga.Handle {
  let members : Array[@moonnaga.StructMember] = fields.map(f => {
    name: f.0,
    ty: f.1,
    binding: None,
    interpolate: None,
    offset: f.2,
  })
  self.shader.types.add({
    name: Some(name),
    inner: @moonnaga.Struct({ members, span, }),
  })
}

///|
/// Add a storage buffer global variable at `@group(group) @binding(binding)`.
pub fn ModuleBuilder::add_storage_buffer(
  self : ModuleBuilder,
  name : String,
  group~ : Int32,
  binding~ : Int32,
  elem_ty~ : @moonnaga.Handle,
  stride~ : Int32,
  read_only~ : Bool = false,
) -> @moonnaga.Handle {
  let arr_ty = self.ty_array(elem_ty, stride~)
  let access : @moonnaga.StorageAccess = if read_only {
    @moonnaga.Read
  } else {
    @moonnaga.ReadWrite
  }
  self.shader.global_variables.add({
    name: Some(name),
    space: @moonnaga.Storage(access),
    binding: Some({ group, binding, }),
    ty: arr_ty,
    init: None,
  })
}

///|
/// Add a uniform buffer global variable at `@group(group) @binding(binding)`.
pub fn ModuleBuilder::add_uniform_buffer(
  self : ModuleBuilder,
  name : String,
  group~ : Int32,
  binding~ : Int32,
  ty~ : @moonnaga.Handle,
) -> @moonnaga.Handle {
  self.shader.global_variables.add({
    name: Some(name),
    space: @moonnaga.Uniform,
    binding: Some({ group, binding, }),
    ty,
    init: None,
  })
}

///|
/// Add a workgroup shared variable.
pub fn ModuleBuilder::add_workgroup_var(
  self : ModuleBuilder,
  name : String,
  ty~ : @moonnaga.Handle,
) -> @moonnaga.Handle {
  self.shader.global_variables.add({
    name: Some(name),
    space: @moonnaga.AddressSpace::WorkGroup,
    binding: None,
    ty,
    init: None,
  })
}

///|
/// Build and register a `@compute @workgroup_size(wx, wy, wz)` entry point.
pub fn ModuleBuilder::add_compute_entry(
  self : ModuleBuilder,
  name : String,
  workgroup_size : (Int32, Int32, Int32),
  build_fn : (FunctionBuilder) -> Unit,
) -> Unit {
  let fb = FunctionBuilder::new(self.shader, self)
  build_fn(fb)
  let func_handle = self.shader.functions.add(fb.func)
  self.shader.entry_points.push({
    name,
    stage: @moonnaga.Compute,
    workgroup_size: [workgroup_size.0, workgroup_size.1, workgroup_size.2],
    workgroup_size_overrides: [None, None, None],
    early_depth_test: None,
    function: func_handle,
  })
}

///|
/// Finalize and return the constructed `@moonnaga.Module`.
pub fn ModuleBuilder::finish(self : ModuleBuilder) -> @moonnaga.Module {
  self.shader
}

///|
/// Typed builder for a function or entry-point body inside a `ModuleBuilder`.
pub struct FunctionBuilder {
  priv shader : @moonnaga.Module
  priv mod_builder : ModuleBuilder
  priv func : @moonnaga.Function
  priv mut stmts : Array[@moonnaga.Statement]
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
/// Append a `@builtin(...)` parameter and return its `FunctionArgument` expression handle.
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
/// Declare a mutable `var` local variable and return its pointer expression handle.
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
