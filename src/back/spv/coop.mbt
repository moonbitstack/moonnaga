// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Emit a subgroup operation using `OpGroupNonUniform*` instructions.
fn Writer::emit_subgroup(
  self : Writer,
  sg : @moonnaga.SubgroupExpr,
  ty : @moonnaga.Handle,
) -> Word raise SpvError {
  let type_id = self.type_word(ty)
  let scope = self.uint_constant(3U) // Subgroup
  let is_float = match self.shader.scalar_of(ty) {
    Some(s) => s.is_float()
    None => false
  }
  let is_signed = match self.shader.scalar_of(ty) {
    Some(s) => s.kind == @moonnaga.Sint
    None => false
  }
  match sg.op {
    @moonnaga.Add => {
      let v = self.expression(sg.arg.unwrap())
      let op : Word = if is_float { 350U } else { 349U }
      self.builder.emit_result(op, type_id, [scope, 0U, v])
    }
    @moonnaga.ExclusiveAdd => {
      let v = self.expression(sg.arg.unwrap())
      let op : Word = if is_float { 350U } else { 349U }
      self.builder.emit_result(op, type_id, [scope, 2U, v])
    }
    @moonnaga.InclusiveAdd => {
      let v = self.expression(sg.arg.unwrap())
      let op : Word = if is_float { 350U } else { 349U }
      self.builder.emit_result(op, type_id, [scope, 1U, v])
    }
    @moonnaga.Mul => {
      let v = self.expression(sg.arg.unwrap())
      let op : Word = if is_float { 352U } else { 351U }
      self.builder.emit_result(op, type_id, [scope, 0U, v])
    }
    @moonnaga.ExclusiveMul => {
      let v = self.expression(sg.arg.unwrap())
      let op : Word = if is_float { 352U } else { 351U }
      self.builder.emit_result(op, type_id, [scope, 2U, v])
    }
    @moonnaga.InclusiveMul => {
      let v = self.expression(sg.arg.unwrap())
      let op : Word = if is_float { 352U } else { 351U }
      self.builder.emit_result(op, type_id, [scope, 1U, v])
    }
    @moonnaga.Min => {
      let v = self.expression(sg.arg.unwrap())
      let op : Word = if is_float {
        355U
      } else if is_signed {
        353U
      } else {
        354U
      }
      self.builder.emit_result(op, type_id, [scope, 0U, v])
    }
    @moonnaga.Max => {
      let v = self.expression(sg.arg.unwrap())
      let op : Word = if is_float {
        358U
      } else if is_signed {
        356U
      } else {
        357U
      }
      self.builder.emit_result(op, type_id, [scope, 0U, v])
    }
    @moonnaga.And => {
      let v = self.expression(sg.arg.unwrap())
      self.builder.emit_result(359U, type_id, [scope, 0U, v])
    }
    @moonnaga.Or => {
      let v = self.expression(sg.arg.unwrap())
      self.builder.emit_result(360U, type_id, [scope, 0U, v])
    }
    @moonnaga.Xor => {
      let v = self.expression(sg.arg.unwrap())
      self.builder.emit_result(361U, type_id, [scope, 0U, v])
    }
    @moonnaga.Broadcast => {
      let v = self.expression(sg.arg.unwrap())
      let lane = self.expression(sg.arg2.unwrap())
      self.builder.emit_result(337U, type_id, [scope, v, lane])
    }
    @moonnaga.BroadcastFirst => {
      let v = self.expression(sg.arg.unwrap())
      self.builder.emit_result(338U, type_id, [scope, v])
    }
    @moonnaga.Ballot => {
      let p = match sg.arg {
        Some(a) => self.expression(a)
        None =>
          self.builder.emit_result(
            op_constant_true,
            self.scalar_word(@moonnaga.boolean()),
            [],
          )
      }
      self.builder.emit_result(339U, type_id, [scope, p])
    }
    @moonnaga.SubgroupAll => {
      let p = self.expression(sg.arg.unwrap())
      self.builder.emit_result(335U, type_id, [scope, p])
    }
    @moonnaga.SubgroupAny => {
      let p = self.expression(sg.arg.unwrap())
      self.builder.emit_result(336U, type_id, [scope, p])
    }
    @moonnaga.Shuffle => {
      let v = self.expression(sg.arg.unwrap())
      let lane = self.expression(sg.arg2.unwrap())
      self.builder.emit_result(345U, type_id, [scope, v, lane])
    }
    @moonnaga.ShuffleXor => {
      let v = self.expression(sg.arg.unwrap())
      let mask = self.expression(sg.arg2.unwrap())
      self.builder.emit_result(346U, type_id, [scope, v, mask])
    }
    @moonnaga.ShuffleUp => {
      let v = self.expression(sg.arg.unwrap())
      let delta = self.expression(sg.arg2.unwrap())
      self.builder.emit_result(347U, type_id, [scope, v, delta])
    }
    @moonnaga.ShuffleDown => {
      let v = self.expression(sg.arg.unwrap())
      let delta = self.expression(sg.arg2.unwrap())
      self.builder.emit_result(348U, type_id, [scope, v, delta])
    }
  }
}
