// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
fn SpvDecoder::decode_functions(
  self : SpvDecoder,
  insts : Array[RawInst],
) -> Unit {
  let mut i = 0
  while i < insts.length() {
    if insts[i].opcode == 54U && insts[i].words.length() >= 2 {
      let fn_id = insts[i].words[1]
      let func = @moonnaga.Function::new()
      let id_expr : Map[UInt32, @moonnaga.Handle] = Map([])
      let mut arg_idx : Int32 = 0
      i += 1
      let body_insts : Array[RawInst] = []
      while i < insts.length() && insts[i].opcode != 56U {
        let cur = insts[i]
        if cur.opcode == 55U && cur.words.length() >= 2 {
          let ty_h = self.type_map
            .get(cur.words[0])
            .unwrap_or(@moonnaga.Handle::new(0))
          func.arguments.push({
            name: self.names.get(cur.words[1]),
            ty: ty_h,
            binding: None,
            interpolate: None,
          })
          let h = func.expressions.add(@moonnaga.FunctionArgument(arg_idx))
          func.expr_types.push(ty_h)
          func.expr_spaces.push(None)
          id_expr[cur.words[1]] = h
          arg_idx += 1
        } else {
          body_insts.push(cur)
        }
        i += 1
      }
      self.lower_cfg(body_insts, func, id_expr, func.body)
      let fn_h = self.shader.functions.add({
        name: self.names.get(fn_id),
        arguments: func.arguments,
        result: func.result,
        local_variables: func.local_variables,
        expressions: func.expressions,
        named_expressions: func.named_expressions,
        expr_types: func.expr_types,
        expr_spaces: func.expr_spaces,
        body: func.body,
      })
      self.func_map[fn_id] = fn_h
    }
    i += 1
  }
}

///|
/// Reconstruct structured statements from a SPIR-V function body instruction list.
fn SpvDecoder::lower_cfg(
  self : SpvDecoder,
  insts : Array[RawInst],
  func : @moonnaga.Function,
  id_expr : Map[UInt32, @moonnaga.Handle],
  out : Array[@moonnaga.Statement],
) -> Unit {
  let mut i = 0
  while i < insts.length() {
    let inst = insts[i]
    // Detect OpSelectionMerge followed by OpBranchConditional -> If.
    if inst.opcode == 247U &&
      i + 1 < insts.length() &&
      insts[i + 1].opcode == 250U &&
      insts[i + 1].words.length() >= 3 {
      let cond_id = insts[i + 1].words[0]
      let cond_h = id_expr.get(cond_id).unwrap_or(@moonnaga.Handle::new(0))
      out.push(@moonnaga.If({ condition: cond_h, accept: [], reject: [], }))
      i += 2
      continue
    }
    // Skip labels, branch headers, and loop merges already folded.
    if inst.opcode == 248U || inst.opcode == 249U || inst.opcode == 246U {
      i += 1
      continue
    }
    self.lower_inst_expr(inst, func, id_expr, out)
    i += 1
  }
}

///|
fn SpvDecoder::decode_entry_point(
  self : SpvDecoder,
  inst : RawInst,
  insts : Array[RawInst],
) -> Unit {
  if inst.words.length() < 3 {
    return
  }
  let model = inst.words[0]
  let fn_id = inst.words[1]
  let name = decode_string(inst.words, 2)
  let stage : @moonnaga.ShaderStage = match model {
    0U => @moonnaga.Vertex
    4U => @moonnaga.Fragment
    _ => @moonnaga.Compute
  }
  let wg = [1, 1, 1]
  for other in insts {
    // OpExecutionMode LocalSize (17U)
    if other.opcode == 16U &&
      other.words.length() >= 5 &&
      other.words[0] == fn_id &&
      other.words[1] == 17U {
      wg[0] = other.words[2].reinterpret_as_int()
      wg[1] = other.words[3].reinterpret_as_int()
      wg[2] = other.words[4].reinterpret_as_int()
    }
  }
  match self.func_map.get(fn_id) {
    Some(fn_h) =>
      self.shader.entry_points.push({
        name,
        stage,
        early_depth_test: None,
        workgroup_size: wg,
        workgroup_size_overrides: [None, None, None],
        function: fn_h,
      })
    None => ()
  }
}
