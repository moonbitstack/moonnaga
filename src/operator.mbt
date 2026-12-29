// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// A literal as the front end read it. The abstract forms are the ones WGSL
/// gives to an unsuffixed number literal before it is forced into a concrete
/// type; they never survive validation.
#derive(Eq)
pub(all) enum Literal {
  F64(Double)
  F32(Float)
  F16(@fp.F16)
  U32(UInt32)
  I32(Int32)
  U64(UInt64)
  I64(Int64)
  Bool(Bool)
  AbstractInt(Int64)
  AbstractFloat(Double)
}

///|
pub impl Debug for Literal with fn to_repr(self) {
  match self {
    F64(v) => Repr::ctor("F64", [(None, Repr(v))])
    F32(v) => Repr::ctor("F32", [(None, Repr(v))])
    F16(v) => Repr::ctor("F16", [(None, Repr(v.to_f32()))])
    U32(v) => Repr::ctor("U32", [(None, Repr(v))])
    I32(v) => Repr::ctor("I32", [(None, Repr(v))])
    U64(v) => Repr::ctor("U64", [(None, Repr(v))])
    I64(v) => Repr::ctor("I64", [(None, Repr(v))])
    Bool(v) => Repr::ctor("Bool", [(None, Repr(v))])
    AbstractInt(v) => Repr::ctor("AbstractInt", [(None, Repr(v))])
    AbstractFloat(v) => Repr::ctor("AbstractFloat", [(None, Repr(v))])
  }
}

///|
#derive(Eq, Debug)
pub(all) enum BinaryOperator {
  Add
  Subtract
  Multiply
  Divide
  Modulo
  Equal
  NotEqual
  Less
  LessEqual
  Greater
  GreaterEqual
  And
  ExclusiveOr
  InclusiveOr
  LogicalAnd
  LogicalOr
  ShiftLeft
  ShiftRight
}

///|
#derive(Eq, Debug)
pub(all) enum UnaryOperator {
  Negate
  LogicalNot
  BitwiseNot
}

///|
#derive(Eq, Debug)
pub(all) enum MathFunction {
  Abs
  Min
  Max
  Clamp
  Saturate
  Cos
  Cosh
  Sin
  Sinh
  Tan
  Tanh
  Acos
  Asin
  Atan
  Atan2
  Asinh
  Acosh
  Atanh
  Radians
  Degrees
  Ceil
  Floor
  Round
  Fract
  Trunc
  Modf
  Frexp
  Ldexp
  Exp
  Exp2
  Log
  Log2
  Pow
  Dot
  Dot4I8Packed
  Dot4U8Packed
  Outer
  Cross
  Distance
  Length
  Normalize
  FaceForward
  Reflect
  Refract
  Sign
  Fma
  Mix
  Step
  SmoothStep
  Sqrt
  InverseSqrt
  Inverse
  Transpose
  Determinant
  QuantizeToF16
  CountTrailingZeros
  CountLeadingZeros
  CountOneBits
  ReverseBits
  ExtractBits
  InsertBits
  FirstTrailingBit
  FirstLeadingBit
  Pack4x8snorm
  Pack4x8unorm
  Pack2x16snorm
  Pack2x16unorm
  Pack2x16float
  Pack4xI8
  Pack4xU8
  Pack4xI8Clamp
  Pack4xU8Clamp
  Unpack4x8snorm
  Unpack4x8unorm
  Unpack2x16snorm
  Unpack2x16unorm
  Unpack2x16float
  Unpack4xI8
  Unpack4xU8
}

///|
#derive(Eq, Debug)
pub(all) enum RelationalFunction {
  All
  Any
  IsNan
  IsInf
}

///|
#derive(Eq, Debug)
pub(all) enum DerivativeAxis {
  X
  Y
  Width
}

///|
#derive(Eq, Debug)
pub(all) enum DerivativeControl {
  Coarse
  Fine
  None
}

///|
#derive(Eq, Debug)
pub(all) enum ImageQueryKind {
  Size
  NumLevels
  NumLayers
  NumSamples
}

///|
#derive(Eq, Debug)
pub(all) enum SwizzleComponent {
  X
  Y
  Z
  W
}

///|
pub fn SwizzleComponent::to_int(self : SwizzleComponent) -> Int32 {
  match self {
    X => 0
    Y => 1
    Z => 2
    W => 3
  }
}

///|
/// How the level of detail of a sampling operation is chosen.
#derive(Eq, Debug)
pub(all) enum SampleLevel {
  /// The hardware picks, which is what a fragment shader usually wants.
  Auto
  /// The base level, what a non-fragment stage has to use.
  Zero
  Exact(Handle)
  Bias(Handle)
  Gradient(Handle, Handle)
}

///|
#derive(Eq, Debug)
pub(all) enum SubgroupOperation {
  Add
  Mul
  Min
  Max
  And
  Or
  Xor
  ExclusiveAdd
  ExclusiveMul
  InclusiveAdd
  InclusiveMul
  Broadcast
  BroadcastFirst
  Shuffle
  ShuffleXor
  ShuffleUp
  ShuffleDown
  Ballot
  SubgroupAll
  SubgroupAny
}
