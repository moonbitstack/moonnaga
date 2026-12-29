// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// The four kinds of scalar WGSL has.
#derive(Eq, Hash, Debug)
pub(all) enum ScalarKind {
  Sint
  Uint
  Float
  Bool
  /// An integer literal whose type the source has not fixed yet. It is
  /// concretised by the first use that needs a width, and never reaches a back
  /// end.
  AbstractInt
  /// The same for a floating-point literal.
  AbstractFloat
}

///|
/// A scalar type: a kind and a width in bytes.
#derive(Eq, Hash, Debug)
pub(all) struct Scalar {
  kind : ScalarKind
  width : Int32
}

///|
pub fn Scalar::new(kind : ScalarKind, width : Int32) -> Scalar {
  { kind, width, }
}

///|
pub fn sint(width : Int32) -> Scalar {
  { kind: Sint, width, }
}

///|
pub fn uint(width : Int32) -> Scalar {
  { kind: Uint, width, }
}

///|
pub fn float(width : Int32) -> Scalar {
  { kind: Float, width, }
}

///|
pub fn boolean() -> Scalar {
  { kind: Bool, width: 4, }
}

///|
pub let scalar_i32 : Scalar = { kind: Sint, width: 4, }

///|
pub let scalar_u32 : Scalar = { kind: Uint, width: 4, }

///|
pub let scalar_f16 : Scalar = { kind: Float, width: 2, }

///|
pub let scalar_f32 : Scalar = { kind: Float, width: 4, }

///|
pub let scalar_f64 : Scalar = { kind: Float, width: 8, }

///|
pub let scalar_i64 : Scalar = { kind: Sint, width: 8, }

///|
pub let scalar_u64 : Scalar = { kind: Uint, width: 8, }

///|
pub let scalar_bool : Scalar = { kind: Bool, width: 4, }

///|
pub fn Scalar::is_float(self : Scalar) -> Bool {
  self.kind == Float || self.kind == AbstractFloat
}

///|
pub fn Scalar::is_integer(self : Scalar) -> Bool {
  self.kind == Sint || self.kind == Uint || self.kind == AbstractInt
}

///|
/// Whether the width is still open, which is true of the abstract types only.
pub fn Scalar::is_abstract(self : Scalar) -> Bool {
  self.kind == AbstractInt || self.kind == AbstractFloat
}

///|
pub fn Scalar::is_bool(self : Scalar) -> Bool {
  self.kind == Bool
}

///|
/// How many components a vector has.
#derive(Eq, Hash, Compare, Debug)
pub(all) enum VectorSize {
  Bi
  Tri
  Quad
}

///|
pub fn VectorSize::to_int(self : VectorSize) -> Int32 {
  match self {
    Bi => 2
    Tri => 3
    Quad => 4
  }
}

///|
/// The vector size with that many components, if there is one.
pub fn VectorSize::from_int(count : Int32) -> VectorSize? {
  match count {
    2 => Some(Bi)
    3 => Some(Tri)
    4 => Some(Quad)
    _ => None
  }
}

///|
/// Where a variable lives, which is what decides who may write it and how it
/// reaches the GPU.
#derive(Eq, Hash, Debug)
pub(all) enum AddressSpace {
  Function
  Private
  WorkGroup
  Uniform
  Storage(StorageAccess)
  PushConstant
  Handle
}

///|
/// The access a storage buffer was declared with.
#derive(Eq, Hash, Debug)
pub(all) enum StorageAccess {
  Read
  Write
  ReadWrite
}

///|
pub fn StorageAccess::may_load(self : StorageAccess) -> Bool {
  match self {
    Read | ReadWrite => true
    Write => false
  }
}

///|
pub fn StorageAccess::may_store(self : StorageAccess) -> Bool {
  match self {
    Write | ReadWrite => true
    Read => false
  }
}

///|
/// The dimensions of a texture.
#derive(Eq, Hash, Debug)
pub(all) enum ImageDimension {
  D1
  D2
  D3
  Cube
}

///|
/// The three ways a handle can reach a texture.
#derive(Eq, Hash, Debug)
pub(all) enum ImageClass {
  Sampling
  Depth
  /// A storage texture, with the access the module declared and the format
  /// name the driver needs.
  Storage(StorageAccess, String)
}
