// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Root-signature binding slot `(register, space)` for HLSL resources.
#derive(Eq, Debug)
pub(all) struct HlslBinding {
  register : Int32
  space : Int32
}

///|
/// Explicit `(group, binding) -> (register, space)` mapping for HLSL SM 6.x.
#derive(Eq, Debug)
pub(all) struct HlslBindingMap {
  bindings : Map[String, HlslBinding]
}

///|
pub fn HlslBindingMap::new() -> HlslBindingMap {
  { bindings: Map([]), }
}

///|
fn hlsl_binding_key(group : Int32, binding : Int32) -> String {
  group.to_string() + ":" + binding.to_string()
}

///|
pub fn HlslBindingMap::set(
  self : HlslBindingMap,
  group : Int32,
  binding : Int32,
  register : Int32,
  space : Int32,
) -> Unit {
  self.bindings.set(hlsl_binding_key(group, binding), { register, space, })
}

///|
pub fn HlslBindingMap::resolve(
  self : HlslBindingMap,
  group : Int32,
  binding : Int32,
) -> HlslBinding {
  self.bindings
  .get(hlsl_binding_key(group, binding))
  .unwrap_or({ register: binding, space: group, })
}

///|
/// Options controlling HLSL Shader Model 6.0–6.8 code generation.
#derive(Eq, Debug)
pub(all) struct HlslOptions {
  shader_model : String
  binding_map : HlslBindingMap
  use_raw_buffers : Bool
  emit_std140_helpers : Bool
  zero_init_workgroup_memory : Bool
}

///|
pub fn HlslOptions::default() -> HlslOptions {
  {
    shader_model: "6.2",
    binding_map: HlslBindingMap::new(),
    use_raw_buffers: false,
    emit_std140_helpers: true,
    zero_init_workgroup_memory: false,
  }
}

///|
fn hlsl_scalar(s : @moonnaga.Scalar) -> String {
  match s.kind {
    Float =>
      if s.width == 2 {
        "float16_t"
      } else if s.width == 8 {
        "double"
      } else {
        "float"
      }
    Sint => if s.width == 8 { "int64_t" } else { "int" }
    Uint => if s.width == 8 { "uint64_t" } else { "uint" }
    Bool => "bool"
    AbstractInt => "int"
    AbstractFloat => "float"
  }
}

///|
fn hlsl_image_type(img : @moonnaga.ImageType) -> String {
  let is_rw = match img.class {
    Storage(Write, _) | Storage(ReadWrite, _) => true
    _ => false
  }
  let prefix = if is_rw { "RW" } else { "" }
  let base = match (img.dim, img.arrayed) {
    (D1, false) => "Texture1D"
    (D1, true) => "Texture1DArray"
    (D2, false) => "Texture2D"
    (D2, true) => "Texture2DArray"
    (D3, _) => "Texture3D"
    (Cube, false) => "TextureCube"
    (Cube, true) => "TextureCubeArray"
  }
  if is_rw {
    prefix + base + "<float4>"
  } else {
    base
  }
}

///|
fn hlsl_coop_type(cm : @moonnaga.CoopMatrixType) -> String {
  "WaveMatrix<" +
  hlsl_scalar(cm.scalar) +
  ", " +
  cm.rows.to_string() +
  ", " +
  cm.cols.to_string() +
  ">"
}

///|
fn hlsl_type(shader : @moonnaga.Module, handle : @moonnaga.Handle) -> String {
  let ty = shader.types.get(handle)
  match ty.name {
    Some(name) => return name
    None => ()
  }
  match ty.inner {
    Scalar(s) => hlsl_scalar(s)
    Vector(v) => hlsl_scalar(v.scalar) + v.size.to_int().to_string()
    Matrix(m) =>
      hlsl_scalar(m.scalar) +
      m.rows.to_int().to_string() +
      "x" +
      m.columns.to_int().to_string()
    Atomic(s) => hlsl_scalar(s)
    Array(a) => hlsl_type(shader, a.base)
    Pointer(p) => hlsl_type(shader, p.base)
    ValuePointer(vp) =>
      match vp.size {
        Some(sz) => hlsl_scalar(vp.scalar) + sz.to_int().to_string()
        None => hlsl_scalar(vp.scalar)
      }
    Image(img) => hlsl_image_type(img)
    Sampler(s) =>
      if s.comparison {
        "SamplerComparisonState"
      } else {
        "SamplerState"
      }
    CoopMatrix(cm) => hlsl_coop_type(cm)
    RayQuery(_) => "RayQuery<RAY_FLAG_NONE>"
    AccelerationStructure(_) => "RaytracingAccelerationStructure"
    BindingArray(ba) => hlsl_type(shader, ba.base)
    Struct(_) => "void"
  }
}

///|
fn hlsl_builtin_semantic(b : @moonnaga.BuiltIn, is_output : Bool) -> String {
  match b {
    Position(_) => " : SV_Position"
    VertexIndex => " : SV_VertexID"
    InstanceIndex => " : SV_InstanceID"
    BaseVertex => " : SV_StartVertexLocation"
    BaseInstance => " : SV_StartInstanceLocation"
    FrontFacing => " : SV_IsFrontFace"
    FragDepth => " : SV_Depth"
    SampleIndex => " : SV_SampleIndex"
    SampleMask => " : SV_Coverage"
    PrimitiveIndex => " : SV_PrimitiveID"
    GlobalInvocationId => " : SV_DispatchThreadID"
    LocalInvocationId => " : SV_GroupThreadID"
    WorkgroupId => " : SV_GroupID"
    LocalInvocationIndex => " : SV_GroupIndex"
    _ => if is_output { " : SV_Target" } else { "" }
  }
}

///|
fn hlsl_binding_semantic(
  binding : @moonnaga.Binding?,
  is_output : Bool,
) -> String {
  match binding {
    Some(BuiltIn(b)) => hlsl_builtin_semantic(b, is_output)
    Some(Location(loc)) =>
      if is_output {
        " : SV_Target" + loc.to_string()
      } else {
        " : TEXCOORD" + loc.to_string()
      }
    None => ""
  }
}

///|
fn hlsl_struct_decl(
  shader : @moonnaga.Module,
  name : String,
  st : @moonnaga.StructType,
  emit_helpers : Bool,
  out : Array[String],
) -> Unit {
  out.push("struct " + name + " {")
  let mut cursor : Int32 = 0
  let mut pad_idx : Int32 = 0
  let mut has_pad = false
  let has_binding = st.members.any(fn(m) { !(m.binding is None) })
  for m in st.members {
    if !has_binding && m.offset > cursor {
      let gap = m.offset - cursor
      let words = (gap + 3) / 4
      out.push(
        "  uint _pad" + pad_idx.to_string() + "[" + words.to_string() + "];",
      )
      pad_idx = pad_idx + 1
      has_pad = true
      cursor = m.offset
    }
    let sem = hlsl_binding_semantic(m.binding, false)
    out.push("  " + hlsl_type(shader, m.ty) + " " + m.name + sem + ";")
    cursor = cursor + shader.layout(m.ty, 0).size
  }
  out.push("};")
  if emit_helpers && has_pad && !has_binding {
    let params : Array[String] = []
    for m in st.members {
      params.push(hlsl_type(shader, m.ty) + " " + m.name)
    }
    out.push(name + " _construct_" + name + "(" + params.join(", ") + ") {")
    out.push("  " + name + " _r = (" + name + ")0;")
    for m in st.members {
      out.push("  _r." + m.name + " = " + m.name + ";")
    }
    out.push("  return _r;")
    out.push("}")
  }
  out.push("")
}

///|
fn hlsl_register(kind : String, b : HlslBinding) -> String {
  " : register(" +
  kind +
  b.register.to_string() +
  ", space" +
  b.space.to_string() +
  ");"
}

///|
fn hlsl_resource_decl(
  shader : @moonnaga.Module,
  g : @moonnaga.GlobalVariable,
  idx : Int32,
  options : HlslOptions,
) -> String? {
  let gname = g.name.unwrap_or("g" + idx.to_string())
  let ty_inner = shader.type_inner(g.ty)
  match (g.space, g.binding) {
    (WorkGroup, _) =>
      Some("groupshared " + hlsl_type(shader, g.ty) + " " + gname + ";")
    (Storage(Read), Some(b)) => {
      let reg = options.binding_map.resolve(b.group, b.binding)
      if options.use_raw_buffers {
        Some("ByteAddressBuffer " + gname + hlsl_register("t", reg))
      } else {
        Some(
          "StructuredBuffer<" +
          hlsl_type(shader, g.ty) +
          "> " +
          gname +
          hlsl_register("t", reg),
        )
      }
    }
    (Storage(_), Some(b)) => {
      let reg = options.binding_map.resolve(b.group, b.binding)
      if options.use_raw_buffers {
        Some("RWByteAddressBuffer " + gname + hlsl_register("u", reg))
      } else {
        Some(
          "RWStructuredBuffer<" +
          hlsl_type(shader, g.ty) +
          "> " +
          gname +
          hlsl_register("u", reg),
        )
      }
    }
    (Uniform, Some(b)) => {
      let reg = options.binding_map.resolve(b.group, b.binding)
      Some(
        "ConstantBuffer<" +
        hlsl_type(shader, g.ty) +
        "> " +
        gname +
        hlsl_register("b", reg),
      )
    }
    (PushConstant, _) =>
      Some(
        "cbuffer " +
        gname +
        "_cb : register(b0, space0) { " +
        hlsl_type(shader, g.ty) +
        " " +
        gname +
        "; };",
      )
    (Handle, Some(b)) => {
      let reg = options.binding_map.resolve(b.group, b.binding)
      match ty_inner {
        Image(img) => {
          let is_rw = match img.class {
            Storage(Write, _) | Storage(ReadWrite, _) => true
            _ => false
          }
          let kind = if is_rw { "u" } else { "t" }
          Some(hlsl_image_type(img) + " " + gname + hlsl_register(kind, reg))
        }
        Sampler(s) => {
          let st = if s.comparison {
            "SamplerComparisonState"
          } else {
            "SamplerState"
          }
          Some(st + " " + gname + hlsl_register("s", reg))
        }
        AccelerationStructure(_) =>
          Some(
            "RaytracingAccelerationStructure " + gname + hlsl_register("t", reg),
          )
        _ => None
      }
    }
    _ => None
  }
}
