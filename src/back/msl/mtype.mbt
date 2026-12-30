// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Explicit Metal slot mapping for `[[buffer(n)]]`, `[[texture(n)]]`, and `[[sampler(n)]]`.
#derive(Eq, Debug)
pub(all) struct MslBindingMap {
  buffers : Map[String, Int32]
  textures : Map[String, Int32]
  samplers : Map[String, Int32]
}

///|
pub fn MslBindingMap::new() -> MslBindingMap {
  { buffers: Map([]), textures: Map([]), samplers: Map([]), }
}

///|
fn msl_binding_key(group : Int32, binding : Int32) -> String {
  group.to_string() + ":" + binding.to_string()
}

///|
pub fn MslBindingMap::set_buffer(
  self : MslBindingMap,
  group : Int32,
  binding : Int32,
  slot : Int32,
) -> Unit {
  self.buffers.set(msl_binding_key(group, binding), slot)
}

///|
pub fn MslBindingMap::set_texture(
  self : MslBindingMap,
  group : Int32,
  binding : Int32,
  slot : Int32,
) -> Unit {
  self.textures.set(msl_binding_key(group, binding), slot)
}

///|
pub fn MslBindingMap::set_sampler(
  self : MslBindingMap,
  group : Int32,
  binding : Int32,
  slot : Int32,
) -> Unit {
  self.samplers.set(msl_binding_key(group, binding), slot)
}

///|
pub fn MslBindingMap::buffer_slot(
  self : MslBindingMap,
  group : Int32,
  binding : Int32,
) -> Int32 {
  self.buffers.get(msl_binding_key(group, binding)).unwrap_or(binding)
}

///|
pub fn MslBindingMap::texture_slot(
  self : MslBindingMap,
  group : Int32,
  binding : Int32,
) -> Int32 {
  self.textures.get(msl_binding_key(group, binding)).unwrap_or(binding)
}

///|
pub fn MslBindingMap::sampler_slot(
  self : MslBindingMap,
  group : Int32,
  binding : Int32,
) -> Int32 {
  self.samplers.get(msl_binding_key(group, binding)).unwrap_or(binding)
}

///|
/// Options controlling MSL code generation (versions 2.1–3.2).
#derive(Eq, Debug)
pub(all) struct MslOptions {
  version : String
  binding_map : MslBindingMap
  argument_buffers : Bool
  argument_buffer_index : Int32
  pack_vec3 : Bool
  zero_init_workgroup_memory : Bool
}

///|
pub fn MslOptions::default() -> MslOptions {
  {
    version: "2.4",
    binding_map: MslBindingMap::new(),
    argument_buffers: false,
    argument_buffer_index: 0,
    pack_vec3: false,
    zero_init_workgroup_memory: false,
  }
}

///|
fn msl_scalar(s : @moonnaga.Scalar) -> String {
  match s.kind {
    Float =>
      if s.width == 2 {
        "half"
      } else if s.width == 8 {
        "double"
      } else {
        "float"
      }
    Sint => if s.width == 8 { "long" } else { "int" }
    Uint => if s.width == 8 { "ulong" } else { "uint" }
    Bool => "bool"
    AbstractInt => "int"
    AbstractFloat => "float"
  }
}

///|
fn msl_vec_type(v : @moonnaga.VectorType, packed : Bool) -> String {
  let sc = msl_scalar(v.scalar)
  if packed && v.size == @moonnaga.Tri {
    "packed_" + sc + "3"
  } else {
    sc + v.size.to_int().to_string()
  }
}

///|
fn msl_access_qual(access : @moonnaga.StorageAccess) -> String {
  match access {
    Read => "access::read"
    Write => "access::write"
    ReadWrite => "access::read_write"
  }
}

///|
fn msl_image_type(img : @moonnaga.ImageType) -> String {
  let is_depth = match img.class {
    Depth => true
    _ => false
  }
  let base = match (img.dim, img.arrayed, is_depth) {
    (D1, false, _) => "texture1d"
    (D1, true, _) => "texture1d_array"
    (D2, false, true) => "depth2d"
    (D2, true, true) => "depth2d_array"
    (D2, false, false) => "texture2d"
    (D2, true, false) => "texture2d_array"
    (D3, _, _) => "texture3d"
    (Cube, false, true) => "depthcube"
    (Cube, true, true) => "depthcube_array"
    (Cube, false, false) => "texturecube"
    (Cube, true, false) => "texturecube_array"
  }
  let access = match img.class {
    Storage(acc, _) => msl_access_qual(acc)
    _ => "access::sample"
  }
  base + "<float, " + access + ">"
}

///|
fn msl_coop_type(cm : @moonnaga.CoopMatrixType) -> String {
  let sc = msl_scalar(cm.scalar)
  "simdgroup_matrix<" +
  sc +
  ", " +
  cm.rows.to_string() +
  ", " +
  cm.cols.to_string() +
  ">"
}

///|
fn msl_type(
  shader : @moonnaga.Module,
  handle : @moonnaga.Handle,
  packed~ : Bool = false,
) -> String {
  let ty = shader.types.get(handle)
  match ty.name {
    Some(name) => return name
    None => ()
  }
  match ty.inner {
    Scalar(s) => msl_scalar(s)
    Vector(v) => msl_vec_type(v, packed)
    Matrix(m) =>
      msl_scalar(m.scalar) +
      m.columns.to_int().to_string() +
      "x" +
      m.rows.to_int().to_string()
    Atomic(s) => if s.kind == Sint { "atomic_int" } else { "atomic_uint" }
    Array(a) =>
      match a.size {
        Fixed(n) =>
          "array<" +
          msl_type(shader, a.base, packed~) +
          ", " +
          n.to_string() +
          ">"
        _ => msl_type(shader, a.base, packed~) + "*"
      }
    Pointer(p) => msl_type(shader, p.base, packed~) + "*"
    ValuePointer(vp) =>
      match vp.size {
        Some(sz) => msl_scalar(vp.scalar) + sz.to_int().to_string() + "*"
        None => msl_scalar(vp.scalar) + "*"
      }
    Image(img) => msl_image_type(img)
    Sampler(_) => "sampler"
    CoopMatrix(cm) => msl_coop_type(cm)
    RayQuery(_) => "raytracing::intersector<raytracing::triangle_data>"
    AccelerationStructure(_) => "raytracing::acceleration_structure<>"
    BindingArray(ba) =>
      match ba.size {
        Fixed(n) =>
          "array<" +
          msl_type(shader, ba.base, packed~) +
          ", " +
          n.to_string() +
          ">"
        _ => msl_type(shader, ba.base, packed~) + "*"
      }
    Struct(_) => "void"
  }
}

///|
fn msl_builtin_attr(b : @moonnaga.BuiltIn) -> String {
  match b {
    Position(_) => " [[position]]"
    VertexIndex => " [[vertex_id]]"
    InstanceIndex => " [[instance_id]]"
    BaseVertex => " [[base_vertex]]"
    BaseInstance => " [[base_instance]]"
    FrontFacing => " [[front_facing]]"
    PointCoord => " [[point_coord]]"
    PointSize => " [[point_size]]"
    SampleIndex => " [[sample_id]]"
    SampleMask => " [[sample_mask]]"
    FragDepth => " [[depth(any)]]"
    PrimitiveIndex => " [[primitive_id]]"
    GlobalInvocationId => " [[thread_position_in_grid]]"
    LocalInvocationId => " [[thread_position_in_threadgroup]]"
    WorkgroupId => " [[threadgroup_position_in_grid]]"
    LocalInvocationIndex => " [[thread_index_in_threadgroup]]"
    NumWorkgroups => " [[threadgroups_per_grid]]"
    SubgroupInvocationId => " [[thread_index_in_simdgroup]]"
    SubgroupSize => " [[threads_per_simdgroup]]"
    SubgroupId => " [[simdgroup_index_in_threadgroup]]"
    NumSubgroups => " [[simdgroups_per_threadgroup]]"
    _ => ""
  }
}

///|
fn msl_binding_attr(binding : @moonnaga.Binding?, is_output : Bool) -> String {
  match binding {
    Some(BuiltIn(b)) => msl_builtin_attr(b)
    Some(Location(loc)) =>
      if is_output {
        " [[color(" + loc.to_string() + ")]]"
      } else {
        " [[attribute(" + loc.to_string() + ")]]"
      }
    None => ""
  }
}

///|
fn msl_struct_decl(
  shader : @moonnaga.Module,
  name : String,
  st : @moonnaga.StructType,
  packed : Bool,
  out : Array[String],
) -> Unit {
  out.push("struct " + name + " {")
  let mut cursor : Int32 = 0
  let mut pad_idx : Int32 = 0
  for m in st.members {
    if m.offset > cursor && m.binding is None {
      let gap = m.offset - cursor
      out.push(
        "  char _pad" + pad_idx.to_string() + "[" + gap.to_string() + "];",
      )
      pad_idx = pad_idx + 1
      cursor = m.offset
    }
    let attr = msl_binding_attr(m.binding, false)
    let use_packed = packed && m.binding is None
    let mty = msl_type(shader, m.ty, packed=use_packed)
    out.push("  " + mty + " " + m.name + attr + ";")
    let lay = shader.layout(m.ty, 0)
    cursor = cursor + lay.size
  }
  if st.span > cursor && st.members.length() > 0 {
    let has_binding = st.members.any(fn(m) { !(m.binding is None) })
    if !has_binding {
      let gap = st.span - cursor
      out.push(
        "  char _pad" + pad_idx.to_string() + "[" + gap.to_string() + "];",
      )
    }
  }
  out.push("};")
  out.push("")
}
