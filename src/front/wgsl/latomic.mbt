// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
fn gather_component(
  index : Int32,
  span : @moonnaga.Span,
) -> @moonnaga.SwizzleComponent raise Failed {
  match index {
    0 => @moonnaga.SwizzleComponent::X
    1 => @moonnaga.SwizzleComponent::Y
    2 => @moonnaga.SwizzleComponent::Z
    3 => @moonnaga.SwizzleComponent::W
    _ => fail("a gather takes a component from 0 to 3", span)
  }
}

///|
/// The array index and the offset that may follow the coordinates of an arrayed
/// texture.
fn Builder::texture_tail(
  self : Builder,
  image : @moonnaga.ImageType,
  args : Array[Expr],
  start : Int32,
  span : @moonnaga.Span,
) -> (@moonnaga.Handle?, @moonnaga.Handle?) raise Failed {
  let mut index = start
  let mut array_index = None
  if image.arrayed && index.to_int() < args.length() {
    array_index = Some(self.lower_value(args[index.to_int()]))
    index = index + 1
  }
  let mut offset = None
  if index.to_int() < args.length() {
    offset = Some(self.lower_value(args[index.to_int()]))
    index = index + 1
  }
  if index.to_int() != args.length() {
    fail("too many arguments", span)
  }
  (array_index, offset)
}

///|
fn Builder::texture_sample(
  self : Builder,
  level : @moonnaga.SampleLevel,
  args : Array[Expr],
  span : @moonnaga.Span,
  tail_start : Int32,
) -> @moonnaga.Handle raise Failed {
  let image = self.lower_value(args[0])
  let info = self.image_of(image, span)
  let sampler = self.lower_value(args[1])
  let coordinate = self.lower_value(args[2])
  let ty = self.texel_type(info)
  let (array_index, offset) = self.texture_tail(info, args, tail_start, span)
  self.emit(
    @moonnaga.ImageSample({
      image,
      sampler,
      gather: None,
      coordinate,
      array_index,
      offset,
      level,
      depth_ref: None,
    }),
    Plain(ty),
  )
}

///|
fn Builder::texture_sample_level(
  self : Builder,
  args : Array[Expr],
  span : @moonnaga.Span,
) -> @moonnaga.Handle raise Failed {
  let image = self.lower_value(args[0])
  let info = self.image_of(image, span)
  let sampler = self.lower_value(args[1])
  let coordinate = self.lower_value(args[2])
  let level = self.lower_value(args[3])
  let ty = self.texel_type(info)
  let (array_index, offset) = self.texture_tail(info, args, 4, span)
  self.emit(
    @moonnaga.ImageSample({
      image,
      sampler,
      gather: None,
      coordinate,
      array_index,
      offset,
      level: @moonnaga.Exact(level),
      depth_ref: None,
    }),
    Plain(ty),
  )
}

///|
fn Builder::texture_load(
  self : Builder,
  args : Array[Expr],
  span : @moonnaga.Span,
) -> @moonnaga.Handle raise Failed {
  let image = self.lower_value(args[0])
  let info = self.image_of(image, span)
  let coordinate = self.lower_value(args[1])
  let mut index = 2
  let mut array_index = None
  if info.arrayed && index.to_int() < args.length() {
    array_index = Some(self.lower_value(args[index.to_int()]))
    index = index + 1
  }
  let mut level = None
  let mut sample = None
  if index.to_int() < args.length() {
    match info.class {
      @moonnaga.Storage(_, _) => ()
      _ => {
        let handle = self.lower_value(args[index.to_int()])
        level = Some(handle)
      }
    }
    index = index + 1
  }
  if index.to_int() < args.length() {
    sample = Some(self.lower_value(args[index.to_int()]))
    index = index + 1
  }
  if index.to_int() != args.length() {
    fail("too many arguments to `textureLoad`", span)
  }
  let ty = self.texel_type(info)
  self.emit(
    @moonnaga.ImageLoad({ image, coordinate, array_index, sample, level, }),
    Plain(ty),
  )
}

///|
fn Builder::texture_store(
  self : Builder,
  args : Array[Expr],
  span : @moonnaga.Span,
) -> @moonnaga.Handle raise Failed {
  let image = self.lower_value(args[0])
  let info = self.image_of(image, span)
  let coordinate = self.lower_value(args[1])
  let value = self.lower_value(args[2])
  let mut array_index = None
  if info.arrayed && args.length() > 3 {
    array_index = Some(self.lower_value(args[3]))
  }
  self.emits.push(
    @moonnaga.ImageStore({ image, coordinate, array_index, value, }),
  )
  self.unit_value()
}

///|
/// The atomic operations. All but the load are statements with a result.
fn Builder::atomic_builtin(
  self : Builder,
  name : String,
  args : Array[Expr],
  span : @moonnaga.Span,
) -> @moonnaga.Handle raise Failed {
  match name {
    "atomicLoad" => {
      let pointer = self.lower_expr(args[0])
      self.as_value(pointer)
    }
    _ => {
      let fun = match name {
        "atomicStore" => @moonnaga.AtomicFunction::AtomicExchange
        "atomicAdd" => @moonnaga.AtomicFunction::AtomicAdd
        "atomicSub" => @moonnaga.AtomicFunction::AtomicSubtract
        "atomicAnd" => @moonnaga.AtomicFunction::AtomicAnd
        "atomicOr" => @moonnaga.AtomicFunction::AtomicInclusiveOr
        "atomicXor" => @moonnaga.AtomicFunction::AtomicExclusiveOr
        "atomicMin" => @moonnaga.AtomicFunction::AtomicMin
        "atomicMax" => @moonnaga.AtomicFunction::AtomicMax
        "atomicExchange" => @moonnaga.AtomicFunction::AtomicExchange
        _ => fail("`\{name}` is not a function this shader declares", span)
      }
      let pointer = self.lower_expr(args[0])
      let value = self.lower_value(args[1])
      let ty = self.type_of(pointer)
      let result = self.emit(
        @moonnaga.AtomicResult({ ty, comparison: false, }),
        Plain(ty),
      )
      self.emits.push(@moonnaga.Atomic({ fun, pointer, value, result, }))
      match name {
        "atomicStore" => self.unit_value()
        _ => result
      }
    }
  }
}
