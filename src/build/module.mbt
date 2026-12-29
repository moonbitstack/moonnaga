// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Typed imperative IR builder for `@moonnaga.Module`, eliminating manual WGSL
/// string concatenation in kernel compilers such as `moontile/wgpu`.
struct ModuleBuilder {
  shader : @moonnaga.Module
  type_cache : Map[String, @moonnaga.Handle]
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
/// Intern and return a cooperative matrix tile type.
pub fn ModuleBuilder::ty_coop_matrix(
  self : ModuleBuilder,
  rows : Int32,
  cols : Int32,
  scalar : @moonnaga.Scalar,
  role : @moonnaga.CoopRole,
) -> @moonnaga.Handle {
  let rname = match role {
    A => "a"
    B => "b"
    Accumulator => "c"
  }
  self.intern_type(
    "coop_\{rows}x\{cols}_\{@moonnaga.scalar_name(scalar)}_\{rname}",
    None,
    @moonnaga.CoopMatrix({ rows, cols, scalar, role, }),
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
/// Build and register a `@vertex` or `@fragment` entry point.
pub fn ModuleBuilder::add_stage_entry(
  self : ModuleBuilder,
  name : String,
  stage : @moonnaga.ShaderStage,
  build_fn : (FunctionBuilder) -> Unit,
) -> Unit {
  let fb = FunctionBuilder::new(self.shader, self)
  build_fn(fb)
  let func_handle = self.shader.functions.add(fb.func)
  self.shader.entry_points.push({
    name,
    stage,
    workgroup_size: [1, 1, 1],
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
