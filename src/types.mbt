// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
#derive(Eq, Debug)
pub(all) struct ImageType {
  dim : ImageDimension
  arrayed : Bool
  class : ImageClass
}

///|
/// A built-in input or output, named by the WebGPU specification.
#derive(Eq, Hash, Debug)
pub(all) enum BuiltIn {
  Position(Bool)
  ViewIndex
  BaseInstance
  BaseVertex
  ClipDistance
  CullDistance
  InstanceIndex
  PointSize
  VertexIndex
  DrawId
  FragDepth
  PointCoord
  FrontFacing
  PrimitiveIndex
  SampleIndex
  SampleMask
  GlobalInvocationId
  LocalInvocationId
  LocalInvocationIndex
  WorkgroupId
  WorkgroupSize
  NumWorkgroups
  NumSubgroups
  SubgroupId
  SubgroupSize
  SubgroupInvocationId
}

///|
/// What a struct member or an entry point argument is bound to.
#derive(Eq, Debug)
pub(all) enum Binding {
  BuiltIn(BuiltIn)
  Location(Int32)
}

///|
/// The interpolation a fragment input asks for.
#derive(Eq, Debug)
pub(all) enum Interpolation {
  Perspective
  Linear
  Flat
}

///|
/// Where in the pixel an interpolated value is taken.
#derive(Eq, Debug)
pub(all) enum Sampling {
  Center
  Centroid
  Sample
  First
  Either
}

///|
#derive(Eq, Debug)
pub(all) struct InterpolationBinding {
  interpolation : Interpolation
  sampling : Sampling?
}

///|
/// The length of an array.
#derive(Eq, Debug)
pub(all) enum ArraySize {
  /// A length the module fixes itself.
  Fixed(Int32)
  /// A length a pipeline constant fills in.
  Override
  /// A length only the bound buffer knows.
  Dynamic
}

///|
#derive(Debug)
pub(all) struct StructMember {
  name : String
  ty : Handle
  binding : Binding?
  offset : Int32
  interpolate : InterpolationBinding?
}

///|
/// Role of a cooperative matrix tile (`SPV_KHR_cooperative_matrix`).
#derive(Eq, Hash, Debug)
pub(all) enum CoopRole {
  A
  B
  Accumulator
}

///|
/// A cooperative matrix tile type (e.g. 16x16 f16/f32 for tensor cores).
#derive(Eq, Hash, Debug)
pub(all) struct CoopMatrixType {
  rows : Int32
  cols : Int32
  scalar : Scalar
  role : CoopRole
}

///|
/// What a type is. A struct's name lives in its [`Type`] rather than here, so
/// two structs are the same type only if they are the same entry.
#derive(Debug)
pub(all) enum TypeInner {
  Scalar(Scalar)
  Vector(VectorType)
  Matrix(MatrixType)
  Atomic(Scalar)
  Pointer(PointerType)
  ValuePointer(ValuePointerType)
  Array(ArrayType)
  Struct(StructType)
  Image(ImageType)
  Sampler(SamplerType)
  AccelerationStructure(AccelerationStructureType)
  RayQuery(RayQueryType)
  BindingArray(BindingArrayType)
  CoopMatrix(CoopMatrixType)
}

///|
#derive(Eq, Debug)
pub(all) struct VectorType {
  size : VectorSize
  scalar : Scalar
}

///|
#derive(Eq, Debug)
pub(all) struct MatrixType {
  columns : VectorSize
  rows : VectorSize
  scalar : Scalar
}

///|
#derive(Eq, Debug)
pub(all) struct PointerType {
  base : Handle
  space : AddressSpace
}

///|
#derive(Eq, Debug)
pub(all) struct ValuePointerType {
  size : VectorSize?
  scalar : Scalar
  space : AddressSpace
}

///|
#derive(Eq, Debug)
pub(all) struct ArrayType {
  base : Handle
  size : ArraySize
  stride : Int32
}

///|
#derive(Debug)
pub(all) struct StructType {
  members : Array[StructMember]
  span : Int32
}

///|
#derive(Eq, Debug)
pub(all) struct SamplerType {
  comparison : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct AccelerationStructureType {
  vertex_return : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct RayQueryType {
  vertex_return : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct BindingArrayType {
  base : Handle
  size : ArraySize
}

///|
/// A named type. A named entry is what WGSL can write down; an anonymous one is
/// what the front end synthesises for images, matrices and the like.
#derive(Debug)
pub(all) struct Type {
  name : String?
  inner : TypeInner
}

///|
pub fn Type::new(name : String?, inner : TypeInner) -> Type {
  { name, inner, }
}

///|
/// Whether the value of this type can be held in a variable, passed by value or
/// stored in a buffer. Opaque handles, pointers and unsized arrays cannot.
pub fn TypeInner::is_data(self : TypeInner) -> Bool {
  match self {
    Scalar(_) | Vector(_) | Matrix(_) | Array(_) | Struct(_) => true
    Atomic(_) => true
    CoopMatrix(_) => true
    Pointer(_) | ValuePointer(_) => false
    Image(_) | Sampler(_) | AccelerationStructure(_) | RayQuery(_) => false
    BindingArray(_) => false
  }
}

///|
pub fn TypeInner::is_sized(self : TypeInner) -> Bool {
  match self {
    Array(array) =>
      match array.size {
        Dynamic => false
        _ => true
      }
    _ => true
  }
}
