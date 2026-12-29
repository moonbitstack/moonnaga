// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// A conversion from one scalar kind or width to another.
#derive(Eq, Debug)
pub(all) struct AsType {
  kind : ScalarKind
  convert : Int32?
}

///|
#derive(Debug)
pub(all) struct ComposeExpr {
  ty : Handle
  components : Array[Handle]
}

///|
#derive(Debug)
pub(all) struct AccessExpr {
  base : Handle
  index : Handle
}

///|
#derive(Debug)
pub(all) struct AccessIndexExpr {
  base : Handle
  index : Int32
}

///|
#derive(Debug)
pub(all) struct SplatExpr {
  size : VectorSize
  value : Handle
}

///|
#derive(Debug)
pub(all) struct SwizzleExpr {
  size : VectorSize
  vector : Handle
  pattern : Array[SwizzleComponent]
}

///|
#derive(Debug)
pub(all) struct ImageSampleExpr {
  image : Handle
  sampler : Handle
  /// Set by a gather: which component of the four texels comes back.
  gather : SwizzleComponent?
  coordinate : Handle
  array_index : Handle?
  offset : Handle?
  level : SampleLevel
  depth_ref : Handle?
}

///|
#derive(Debug)
pub(all) struct ImageLoadExpr {
  image : Handle
  coordinate : Handle
  array_index : Handle?
  sample : Handle?
  level : Handle?
}

///|
#derive(Debug)
pub(all) struct ImageQueryExpr {
  image : Handle
  query : ImageQueryKind
}

///|
#derive(Debug)
pub(all) struct UnaryExpr {
  op : UnaryOperator
  expr : Handle
}

///|
#derive(Debug)
pub(all) struct BinaryExpr {
  op : BinaryOperator
  left : Handle
  right : Handle
}

///|
#derive(Debug)
pub(all) struct SelectExpr {
  condition : Handle
  accept : Handle
  reject : Handle
}

///|
#derive(Debug)
pub(all) struct DerivativeExpr {
  axis : DerivativeAxis
  ctrl : DerivativeControl
  expr : Handle
}

///|
#derive(Debug)
pub(all) struct RelationalExpr {
  fun : RelationalFunction
  argument : Handle
}

///|
#derive(Debug)
pub(all) struct MathExpr {
  fun : MathFunction
  arg : Handle
  arg1 : Handle?
  arg2 : Handle?
  arg3 : Handle?
}

///|
#derive(Debug)
pub(all) struct AsExpr {
  expr : Handle
  kind : ScalarKind
  convert : Int32?
}

///|
#derive(Debug)
pub(all) struct AtomicResultExpr {
  ty : Handle
  comparison : Bool
}

///|
#derive(Debug)
pub(all) struct SubgroupExpr {
  op : SubgroupOperation
  arg : Handle?
  arg2 : Handle?
}

///|
/// One expression of a function or of a constant initialiser.
///
/// Expressions are a flat arena rather than a tree: a node refers to its
/// operands by handle, and the front end appends in evaluation order. That is
/// what lets a writer decide where a temporary is needed without walking the
/// same subtree twice.
#derive(Debug)
pub(all) enum Expression {
  Literal(Literal)
  Constant(Handle)
  Override(Handle)
  ZeroValue(Handle)
  Compose(ComposeExpr)
  Access(AccessExpr)
  AccessIndex(AccessIndexExpr)
  Splat(SplatExpr)
  Swizzle(SwizzleExpr)
  FunctionArgument(Int32)
  GlobalVariable(Handle)
  LocalVariable(Handle)
  Load(Handle)
  ImageSample(ImageSampleExpr)
  ImageLoad(ImageLoadExpr)
  ImageQuery(ImageQueryExpr)
  Unary(UnaryExpr)
  Binary(BinaryExpr)
  Select(SelectExpr)
  Derivative(DerivativeExpr)
  Relational(RelationalExpr)
  Math(MathExpr)
  As(AsExpr)
  Subgroup(SubgroupExpr)
  CallResult(Handle)
  AtomicResult(AtomicResultExpr)
  WorkGroupUniformLoadResult(Handle)
  ArrayLength(Handle)
}
