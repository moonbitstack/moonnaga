// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Resolves a written type to a handle, adding the type to the module the first
/// time it appears.
fn Builder::resolve_type(
  self : Builder,
  expr : TypeExpr,
) -> @moonnaga.Handle raise Failed {
  match expr {
    Pointer(pointer) => {
      let base = self.resolve_type(pointer.base)
      let space = match pointer.space {
        "function" => @moonnaga.Function
        "private" => @moonnaga.Private
        "workgroup" => @moonnaga.WorkGroup
        "uniform" => @moonnaga.Uniform
        "storage" => {
          let access = match pointer.access {
            Some("read_write") => @moonnaga.ReadWrite
            Some("write") => @moonnaga.Write
            _ => @moonnaga.Read
          }
          @moonnaga.Storage(access)
        }
        "push_constant" => @moonnaga.PushConstant
        other => fail("`\{other}` is not an address space", pointer.span)
      }
      self.types.pointer_type(base, space)
    }
    Named(name, args, span) => self.resolve_named(name, args, span)
  }
}

///|
fn Builder::resolve_named(
  self : Builder,
  name : String,
  args : Array[TemplateArg],
  span : @moonnaga.Span,
) -> @moonnaga.Handle raise Failed {
  match name {
    "i32" => self.types.scalar_type(@moonnaga.scalar_i32)
    "u32" => self.types.scalar_type(@moonnaga.scalar_u32)
    "f32" => self.types.scalar_type(@moonnaga.scalar_f32)
    "f64" => self.types.scalar_type(@moonnaga.scalar_f64)
    "i64" => self.types.scalar_type(@moonnaga.scalar_i64)
    "u64" => self.types.scalar_type(@moonnaga.scalar_u64)
    "f16" => self.types.scalar_type(@moonnaga.float(2))
    "bool" => self.types.scalar_type(@moonnaga.boolean())
    "vec2f" | "vec3f" | "vec4f" =>
      self.types.vector_type(
        match name {
          "vec2f" => @moonnaga.Bi
          "vec3f" => @moonnaga.Tri
          _ => @moonnaga.Quad
        },
        @moonnaga.scalar_f32,
      )
    "vec2i" | "vec3i" | "vec4i" =>
      self.types.vector_type(
        match name {
          "vec2i" => @moonnaga.Bi
          "vec3i" => @moonnaga.Tri
          _ => @moonnaga.Quad
        },
        @moonnaga.scalar_i32,
      )
    "vec2u" | "vec3u" | "vec4u" =>
      self.types.vector_type(
        match name {
          "vec2u" => @moonnaga.Bi
          "vec3u" => @moonnaga.Tri
          _ => @moonnaga.Quad
        },
        @moonnaga.scalar_u32,
      )
    "mat2x2f" =>
      self.types.matrix_type(@moonnaga.Bi, @moonnaga.Bi, @moonnaga.scalar_f32)
    "mat3x3f" =>
      self.types.matrix_type(@moonnaga.Tri, @moonnaga.Tri, @moonnaga.scalar_f32)
    "mat4x4f" =>
      self.types.matrix_type(
        @moonnaga.Quad,
        @moonnaga.Quad,
        @moonnaga.scalar_f32,
      )
    "vec2" | "vec3" | "vec4" => {
      let size = match name {
        "vec2" => @moonnaga.Bi
        "vec3" => @moonnaga.Tri
        _ => @moonnaga.Quad
      }
      let scalar = self.scalar_argument(args, 0, span)
      self.types.vector_type(size, scalar)
    }
    "mat2x2"
    | "mat2x3"
    | "mat2x4"
    | "mat3x2"
    | "mat3x3"
    | "mat3x4"
    | "mat4x2"
    | "mat4x3"
    | "mat4x4" => {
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
      let scalar = self.scalar_argument(args, 0, span)
      self.types.matrix_type(columns, rows, scalar)
    }
    "array" => {
      if args.length() == 0 {
        return fail("an array needs an element type", span)
      }
      let base = self.resolve_type_arg(args[0], span)
      let size = if args.length() > 1 {
        match args[1] {
          Expr(expr) => @moonnaga.Fixed(self.const_int(expr))
          Type(_) => fail("an array length is an expression", span)
        }
      } else {
        @moonnaga.Dynamic
      }
      self.types.array_type(base, size)
    }
    "binding_array" => {
      if args.length() == 0 {
        return fail("a binding array needs an element type", span)
      }
      let base = self.resolve_type_arg(args[0], span)
      let size = if args.length() > 1 {
        match args[1] {
          Expr(expr) => @moonnaga.Fixed(self.const_int(expr))
          Type(_) => fail("a binding array length is an expression", span)
        }
      } else {
        @moonnaga.Dynamic
      }
      self.types.binding_array_type(base, size)
    }
    "atomic" => {
      let scalar = self.scalar_argument(args, 0, span)
      self.types.atomic_type(scalar)
    }
    "sampler" => self.types.sampler_type(false)
    "sampler_comparison" => self.types.sampler_type(true)
    "texture_external" =>
      self.types.image_type(@moonnaga.D2, false, @moonnaga.Sampling)
    "acceleration_structure" =>
      self.types.intern(
        "accel",
        @moonnaga.Type::new(
          None,
          AccelerationStructure({ vertex_return: false, }),
        ),
      )
    "ray_query" =>
      self.types.intern(
        "ray_query",
        @moonnaga.Type::new(None, RayQuery({ vertex_return: false, })),
      )
    _ => {
      if name.has_prefix("texture_") {
        return self.resolve_texture(name, args, span)
      }
      match self.types.lookup(name) {
        Some(handle) => handle
        None => fail("`\{name}` is not a type", span)
      }
    }
  }
}

///|
fn Builder::resolve_type_arg(
  self : Builder,
  arg : TemplateArg,
  span : @moonnaga.Span,
) -> @moonnaga.Handle raise Failed {
  match arg {
    Type(expr) => self.resolve_type(expr)
    Expr(_) => fail("expected a type", span)
  }
}

///|
/// The scalar a `vec` or `mat` is made of, or `f32` when the source left it out.
fn Builder::scalar_argument(
  self : Builder,
  args : Array[TemplateArg],
  index : Int32,
  span : @moonnaga.Span,
) -> @moonnaga.Scalar raise Failed {
  if args.length() <= index {
    return @moonnaga.scalar_f32
  }
  let handle = self.resolve_type_arg(args[index.to_int()], span)
  match self.shader().type_inner(handle) {
    Scalar(scalar) => scalar
    _ => fail("expected a scalar type", span)
  }
}

///|
fn Builder::resolve_texture(
  self : Builder,
  name : String,
  args : Array[TemplateArg],
  span : @moonnaga.Span,
) -> @moonnaga.Handle raise Failed {
  match name {
    "texture_1d" =>
      self.types.image_type(@moonnaga.D1, false, @moonnaga.Sampling)
    "texture_2d" =>
      self.types.image_type(@moonnaga.D2, false, @moonnaga.Sampling)
    "texture_2d_array" =>
      self.types.image_type(@moonnaga.D2, true, @moonnaga.Sampling)
    "texture_3d" =>
      self.types.image_type(@moonnaga.D3, false, @moonnaga.Sampling)
    "texture_cube" =>
      self.types.image_type(@moonnaga.Cube, false, @moonnaga.Sampling)
    "texture_cube_array" =>
      self.types.image_type(@moonnaga.Cube, true, @moonnaga.Sampling)
    "texture_multisampled_2d" =>
      self.types.image_type(@moonnaga.D2, false, @moonnaga.Sampling)
    "texture_depth_2d" =>
      self.types.image_type(@moonnaga.D2, false, @moonnaga.Depth)
    "texture_depth_2d_array" =>
      self.types.image_type(@moonnaga.D2, true, @moonnaga.Depth)
    "texture_depth_cube" =>
      self.types.image_type(@moonnaga.Cube, false, @moonnaga.Depth)
    "texture_depth_cube_array" =>
      self.types.image_type(@moonnaga.Cube, true, @moonnaga.Depth)
    "texture_depth_multisampled_2d" =>
      self.types.image_type(@moonnaga.D2, false, @moonnaga.Depth)
    "texture_storage_1d"
    | "texture_storage_2d"
    | "texture_storage_2d_array"
    | "texture_storage_3d" => {
      let dim = if name == "texture_storage_2d" ||
        name == "texture_storage_2d_array" {
        @moonnaga.D2
      } else if name == "texture_storage_3d" {
        @moonnaga.D3
      } else {
        @moonnaga.D1
      }
      let arrayed = name == "texture_storage_2d_array"
      let format = if args.length() > 0 {
        match args[0] {
          Type(Named(format_name, _, _)) => format_name
          _ => fail("expected a texel format", span)
        }
      } else {
        fail("a storage texture needs a format", span)
      }
      let access = if args.length() > 1 {
        match args[1] {
          Type(Named(word, _, _)) =>
            match word {
              "read" => @moonnaga.Read
              "write" => @moonnaga.Write
              "read_write" => @moonnaga.ReadWrite
              "atomic" => @moonnaga.ReadWrite
              other => fail("`\{other}` is not an access mode", span)
            }
          _ => fail("expected an access mode", span)
        }
      } else {
        @moonnaga.Write
      }
      self.types.image_type(
        dim,
        arrayed,
        @moonnaga.ImageClass::Storage(access, format),
      )
    }
    _ => fail("`\{name}` is not a texture type", span)
  }
}
