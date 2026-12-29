// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
fn SpvDecoder::lower_inst_expr(
  self : SpvDecoder,
  inst : RawInst,
  func : @moonnaga.Function,
  id_expr : Map[UInt32, @moonnaga.Handle],
  stmts : Array[@moonnaga.Statement],
) -> Unit {
  let get_op = fn(id : UInt32) -> @moonnaga.Handle? {
    match id_expr.get(id) {
      Some(h) => Some(h)
      None =>
        match self.global_map.get(id) {
          Some(gh) => {
            let g = self.shader.global_variables.get(gh)
            let h = func.expressions.add(@moonnaga.GlobalVariable(gh))
            func.expr_types.push(g.ty)
            func.expr_spaces.push(Some(g.space))
            id_expr[id] = h
            Some(h)
          }
          None =>
            match self.constant_handles.get(id) {
              Some(ch) => {
                let c = self.shader.constants.get(ch)
                let h = func.expressions.add(@moonnaga.Constant(ch))
                func.expr_types.push(c.ty)
                func.expr_spaces.push(None)
                id_expr[id] = h
                Some(h)
              }
              None => None
            }
        }
    }
  }
  let emit = fn(
    res_id : UInt32,
    ty_id : UInt32,
    expr : @moonnaga.Expression,
    space : @moonnaga.AddressSpace?,
  ) -> Unit {
    let ty_h = self.type_map.get(ty_id).unwrap_or(@moonnaga.Handle::new(0))
    let h = func.expressions.add(expr)
    func.expr_types.push(ty_h)
    func.expr_spaces.push(space)
    stmts.push(@moonnaga.Emit(h))
    id_expr[res_id] = h
  }
  match inst.opcode {
    // OpLoad
    61U =>
      if inst.words.length() >= 3 {
        match get_op(inst.words[2]) {
          Some(ptr) =>
            emit(inst.words[1], inst.words[0], @moonnaga.Load(ptr), None)
          None => ()
        }
      }
    // OpStore
    62U =>
      if inst.words.length() >= 2 {
        match (get_op(inst.words[0]), get_op(inst.words[1])) {
          (Some(ptr), Some(val)) =>
            stmts.push(@moonnaga.Store({ pointer: ptr, value: val, }))
          _ => ()
        }
      }
    // OpAccessChain
    65U =>
      if inst.words.length() >= 4 {
        match (get_op(inst.words[2]), get_op(inst.words[3])) {
          (Some(base), Some(idx)) =>
            emit(
              inst.words[1],
              inst.words[0],
              @moonnaga.Access({ base, index: idx, }),
              None,
            )
          _ => ()
        }
      }
    // OpCompositeConstruct
    80U =>
      if inst.words.length() >= 2 {
        let comps : Array[@moonnaga.Handle] = []
        for k in 2..<inst.words.length() {
          match get_op(inst.words[k]) {
            Some(c) => comps.push(c)
            None => ()
          }
        }
        let ty_h = self.type_map
          .get(inst.words[0])
          .unwrap_or(@moonnaga.Handle::new(0))
        emit(
          inst.words[1],
          inst.words[0],
          @moonnaga.Compose({ ty: ty_h, components: comps, }),
          None,
        )
      }
    // OpExtInst (GLSL.std.450)
    12U =>
      if inst.words.length() >= 5 && self.glsl_ext_ids.contains(inst.words[2]) {
        match map_glsl_math(inst.words[3]) {
          Some(fun) =>
            match get_op(inst.words[4]) {
              Some(arg0) => {
                let arg1 = if inst.words.length() > 5 {
                  get_op(inst.words[5])
                } else {
                  None
                }
                let arg2 = if inst.words.length() > 6 {
                  get_op(inst.words[6])
                } else {
                  None
                }
                emit(
                  inst.words[1],
                  inst.words[0],
                  @moonnaga.Math({ fun, arg: arg0, arg1, arg2, arg3: None, }),
                  None,
                )
              }
              None => ()
            }
          None => ()
        }
      }
    // Binary ops
    128U
    | 129U
    | 130U
    | 131U
    | 132U
    | 133U
    | 134U
    | 135U
    | 136U
    | 137U
    | 138U
    | 141U
    | 166U
    | 167U
    | 170U
    | 171U
    | 172U
    | 173U
    | 177U
    | 178U
    | 180U
    | 182U
    | 184U
    | 186U
    | 188U
    | 190U
    | 191U
    | 192U
    | 194U
    | 195U
    | 196U
    | 199U
    | 202U =>
      if inst.words.length() >= 4 {
        match (get_op(inst.words[2]), get_op(inst.words[3])) {
          (Some(left), Some(right)) => {
            let op = match inst.opcode {
              128U | 129U => @moonnaga.BinaryOperator::Add
              130U | 131U => @moonnaga.BinaryOperator::Subtract
              132U | 133U => @moonnaga.BinaryOperator::Multiply
              134U | 135U | 136U => @moonnaga.BinaryOperator::Divide
              137U | 138U | 141U => @moonnaga.BinaryOperator::Modulo
              166U => @moonnaga.BinaryOperator::LogicalAnd
              167U => @moonnaga.BinaryOperator::LogicalOr
              170U | 180U => @moonnaga.BinaryOperator::Equal
              171U | 182U => @moonnaga.BinaryOperator::NotEqual
              172U | 173U | 186U => @moonnaga.BinaryOperator::Greater
              177U | 178U | 184U => @moonnaga.BinaryOperator::Less
              188U | 194U | 195U => @moonnaga.BinaryOperator::LessEqual
              190U | 191U | 192U => @moonnaga.BinaryOperator::GreaterEqual
              196U => @moonnaga.BinaryOperator::ShiftLeft
              199U => @moonnaga.BinaryOperator::And
              202U => @moonnaga.BinaryOperator::ExclusiveOr
              _ => @moonnaga.BinaryOperator::Add
            }
            emit(
              inst.words[1],
              inst.words[0],
              @moonnaga.Binary({ op, left, right, }),
              None,
            )
          }
          _ => ()
        }
      }
    // OpControlBarrier
    224U => stmts.push(@moonnaga.ControlBarrier(@moonnaga.Workgroup))
    // OpMemoryBarrier
    225U => stmts.push(@moonnaga.MemoryBarrier(@moonnaga.Storage))
    // OpReturn
    253U => stmts.push(@moonnaga.Return(None))
    // OpReturnValue
    254U =>
      if inst.words.length() >= 1 {
        stmts.push(@moonnaga.Return(get_op(inst.words[0])))
      }
    _ => ()
  }
}
