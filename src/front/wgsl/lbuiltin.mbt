// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// The calls that are statements rather than values, plus subgroup and derivative builtins.
fn Builder::call_builtin(
  self : Builder,
  name : String,
  args : Array[Expr],
  span : @moonnaga.Span,
) -> @moonnaga.Handle raise Failed {
  match name {
    "workgroupBarrier" => {
      self.emits.push(@moonnaga.ControlBarrier(@moonnaga.Workgroup))
      return self.unit_value()
    }
    "subgroupBarrier" => {
      self.emits.push(@moonnaga.ControlBarrier(@moonnaga.Subgroup))
      return self.unit_value()
    }
    "subgroupAdd"
    | "subgroupMul"
    | "subgroupMin"
    | "subgroupMax"
    | "subgroupAnd"
    | "subgroupOr"
    | "subgroupXor"
    | "subgroupExclusiveAdd"
    | "subgroupExclusiveMul"
    | "subgroupInclusiveAdd"
    | "subgroupInclusiveMul"
    | "subgroupBroadcastFirst" => {
      let val = self.lower_value(args[0])
      let op : @moonnaga.SubgroupOperation = match name {
        "subgroupAdd" => Add
        "subgroupMul" => Mul
        "subgroupMin" => Min
        "subgroupMax" => Max
        "subgroupAnd" => And
        "subgroupOr" => Or
        "subgroupXor" => Xor
        "subgroupExclusiveAdd" => ExclusiveAdd
        "subgroupExclusiveMul" => ExclusiveMul
        "subgroupInclusiveAdd" => InclusiveAdd
        "subgroupInclusiveMul" => InclusiveMul
        _ => BroadcastFirst
      }
      return self.emit(
        @moonnaga.Subgroup({ op, arg: Some(val), arg2: None, }),
        Plain(self.type_of(val)),
      )
    }
    "subgroupBroadcast"
    | "subgroupShuffle"
    | "subgroupShuffleXor"
    | "subgroupShuffleUp"
    | "subgroupShuffleDown" => {
      let val = self.lower_value(args[0])
      let lane = self.lower_value(args[1])
      let op : @moonnaga.SubgroupOperation = match name {
        "subgroupBroadcast" => Broadcast
        "subgroupShuffle" => Shuffle
        "subgroupShuffleXor" => ShuffleXor
        "subgroupShuffleUp" => ShuffleUp
        _ => ShuffleDown
      }
      return self.emit(
        @moonnaga.Subgroup({ op, arg: Some(val), arg2: Some(lane), }),
        Plain(self.type_of(val)),
      )
    }
    "subgroupBallot" => {
      let arg = if args.is_empty() {
        None
      } else {
        Some(self.lower_value(args[0]))
      }
      let ty = self.types.vector_type(@moonnaga.Quad, @moonnaga.scalar_u32)
      return self.emit(
        @moonnaga.Subgroup({ op: Ballot, arg, arg2: None, }),
        Plain(ty),
      )
    }
    "subgroupAll" | "subgroupAny" => {
      let val = self.lower_value(args[0])
      let op : @moonnaga.SubgroupOperation = if name == "subgroupAll" {
        SubgroupAll
      } else {
        SubgroupAny
      }
      let ty = self.types.scalar_type(@moonnaga.boolean())
      return self.emit(
        @moonnaga.Subgroup({ op, arg: Some(val), arg2: None, }),
        Plain(ty),
      )
    }
    "storageBarrier" => {
      self.emits.push(@moonnaga.MemoryBarrier(@moonnaga.Storage))
      return self.unit_value()
    }
    "textureBarrier" => {
      self.emits.push(@moonnaga.MemoryBarrier(@moonnaga.Texture))
      return self.unit_value()
    }
    "arrayLength" => {
      let pointer = self.lower_expr(args[0])
      let ty = self.types.scalar_type(@moonnaga.scalar_u32)
      return self.emit(@moonnaga.ArrayLength(pointer), Plain(ty))
    }
    "select" => {
      let accept = self.lower_value(args[0])
      let reject = self.lower_value(args[1])
      self.coerce(reject, self.type_of(accept))
      let condition = self.lower_value(args[2])
      return self.emit(
        @moonnaga.Select({ condition, accept, reject, }),
        Plain(self.type_of(accept)),
      )
    }
    "all" | "any" | "isNan" | "isInf" => {
      let value = self.lower_value(args[0])
      let fun = match name {
        "all" => @moonnaga.All
        "any" => @moonnaga.Any
        "isNan" => @moonnaga.IsNan
        _ => @moonnaga.IsInf
      }
      let ty = match self.shader().type_inner(self.type_of(value)) {
        Vector(vector) =>
          self.types.vector_type(vector.size, @moonnaga.boolean())
        _ => self.types.scalar_type(@moonnaga.boolean())
      }
      return self.emit(
        @moonnaga.Relational({ fun, argument: value, }),
        Plain(ty),
      )
    }
    "dpdx"
    | "dpdy"
    | "fwidth"
    | "dpdxCoarse"
    | "dpdyCoarse"
    | "dpdxFine"
    | "dpdyFine"
    | "fwidthCoarse"
    | "fwidthFine" => {
      let value = self.lower_value(args[0])
      let (axis, ctrl) = match name {
        "dpdx" => (@moonnaga.DerivativeAxis::X, @moonnaga.None)
        "dpdy" => (@moonnaga.DerivativeAxis::Y, @moonnaga.None)
        "fwidth" => (@moonnaga.DerivativeAxis::Width, @moonnaga.None)
        "dpdxCoarse" => (@moonnaga.DerivativeAxis::X, @moonnaga.Coarse)
        "dpdyCoarse" => (@moonnaga.DerivativeAxis::Y, @moonnaga.Coarse)
        "dpdxFine" => (@moonnaga.DerivativeAxis::X, @moonnaga.Fine)
        "fwidthCoarse" => (@moonnaga.DerivativeAxis::Width, @moonnaga.Coarse)
        "fwidthFine" => (@moonnaga.DerivativeAxis::Width, @moonnaga.Fine)
        _ => (@moonnaga.DerivativeAxis::Y, @moonnaga.Fine)
      }
      return self.emit(
        @moonnaga.Derivative({ axis, ctrl, expr: value, }),
        Plain(self.type_of(value)),
      )
    }
    "workgroupUniformLoad" => {
      let pointer = self.lower_expr(args[0])
      let ty = self.type_of(pointer)
      let result = self.emit(
        @moonnaga.WorkGroupUniformLoadResult(pointer),
        Plain(ty),
      )
      self.emits.push(@moonnaga.WorkGroupUniformLoad({ pointer, result, }))
      return result
    }
    _ =>
      match math_by_name(name) {
        Some(fun) => self.math_call(fun, args, span)
        None =>
          if name.has_prefix("texture") || name.has_prefix("atomic") {
            self.call_resource_builtin(name, args, span)
          } else {
            fail(
              "`\{name}` is not a function this shader or the language declares",
              span,
            )
          }
      }
  }
}

///|
fn Builder::unit_value(self : Builder) -> @moonnaga.Handle {
  let ty = self.types.scalar_type(@moonnaga.boolean())
  self.emit(@moonnaga.ZeroValue(ty), Plain(ty))
}
