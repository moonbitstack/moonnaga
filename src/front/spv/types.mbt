// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
fn SpvDecoder::decode_type_or_const(self : SpvDecoder, inst : RawInst) -> Unit {
  match inst.opcode {
    // OpTypeBool
    20U =>
      if inst.words.length() >= 1 {
        let h = self.shader.types.add({
          name: None,
          inner: @moonnaga.Scalar(@moonnaga.scalar_bool),
        })
        self.type_map[inst.words[0]] = h
      }
    // OpTypeInt
    21U =>
      if inst.words.length() >= 3 {
        let width = inst.words[1].reinterpret_as_int() / 8
        let signed = inst.words[2] != 0U
        let scalar = if signed {
          @moonnaga.sint(width)
        } else {
          @moonnaga.uint(width)
        }
        let h = self.shader.types.add({
          name: None,
          inner: @moonnaga.Scalar(scalar),
        })
        self.type_map[inst.words[0]] = h
      }
    // OpTypeFloat
    22U =>
      if inst.words.length() >= 2 {
        let width = inst.words[1].reinterpret_as_int() / 8
        let h = self.shader.types.add({
          name: None,
          inner: @moonnaga.Scalar(@moonnaga.float(width)),
        })
        self.type_map[inst.words[0]] = h
      }
    // OpTypeVector
    23U =>
      if inst.words.length() >= 3 {
        match self.type_map.get(inst.words[1]) {
          Some(comp_h) => {
            let scalar = self.shader
              .scalar_of(comp_h)
              .unwrap_or(@moonnaga.scalar_f32)
            let size = @moonnaga.VectorSize::from_int(
              inst.words[2].reinterpret_as_int(),
            ).unwrap_or(@moonnaga.Quad)
            let h = self.shader.types.add({
              name: None,
              inner: @moonnaga.Vector({ size, scalar, }),
            })
            self.type_map[inst.words[0]] = h
          }
          None => ()
        }
      }
    // OpTypeMatrix
    24U =>
      if inst.words.length() >= 3 {
        match self.type_map.get(inst.words[1]) {
          Some(col_h) =>
            match self.shader.type_inner(col_h) {
              @moonnaga.Vector(v) => {
                let cols = @moonnaga.VectorSize::from_int(
                  inst.words[2].reinterpret_as_int(),
                ).unwrap_or(@moonnaga.Quad)
                let h = self.shader.types.add({
                  name: None,
                  inner: @moonnaga.Matrix({
                    columns: cols,
                    rows: v.size,
                    scalar: v.scalar,
                  }),
                })
                self.type_map[inst.words[0]] = h
              }
              _ => ()
            }
          None => ()
        }
      }
    // OpTypeSampler
    26U =>
      if inst.words.length() >= 1 {
        let h = self.shader.types.add({
          name: None,
          inner: @moonnaga.Sampler({ comparison: false, }),
        })
        self.type_map[inst.words[0]] = h
      }
    // OpTypeArray / OpTypeRuntimeArray
    28U | 29U =>
      if inst.words.length() >= 2 {
        match self.type_map.get(inst.words[1]) {
          Some(base_h) => {
            let stride = self
              .find_decoration(inst.words[0], 6U)
              .unwrap_or(4U)
              .reinterpret_as_int()
            let size : @moonnaga.ArraySize = if inst.opcode == 28U &&
              inst.words.length() >= 3 {
              @moonnaga.Fixed(self.eval_u32_const(inst.words[2]))
            } else {
              @moonnaga.Dynamic
            }
            let h = self.shader.types.add({
              name: None,
              inner: @moonnaga.Array({ base: base_h, size, stride, }),
            })
            self.type_map[inst.words[0]] = h
          }
          None => ()
        }
      }
    // OpTypeStruct
    30U =>
      if inst.words.length() >= 1 {
        let id = inst.words[0]
        let members : Array[@moonnaga.StructMember] = []
        let mut span : Int32 = 0
        for mi in 1..<inst.words.length() {
          let m_ty = self.type_map
            .get(inst.words[mi])
            .unwrap_or(@moonnaga.Handle::new(0))
          let idx = mi - 1
          let offset = self
            .find_member_decoration(id, idx, 35U)
            .unwrap_or(span.reinterpret_as_uint())
            .reinterpret_as_int()
          let binding : @moonnaga.Binding? = match
            self.find_member_decoration(id, idx, 11U) {
            Some(b) => Some(@moonnaga.BuiltIn(map_builtin(b)))
            None =>
              match self.find_member_decoration(id, idx, 30U) {
                Some(loc) => Some(@moonnaga.Location(loc.reinterpret_as_int()))
                None => None
              }
          }
          members.push({
            name: "m" + idx.to_string(),
            ty: m_ty,
            binding,
            offset,
            interpolate: None,
          })
          let end_off = offset + self.shader.size_of(m_ty)
          if end_off > span {
            span = end_off
          }
        }
        let h = self.shader.types.add({
          name: self.names.get(id),
          inner: @moonnaga.Struct({ members, span, }),
        })
        self.type_map[id] = h
      }
    // OpTypePointer
    32U =>
      if inst.words.length() >= 3 {
        let id = inst.words[0]
        let sc = inst.words[1]
        let base_id = inst.words[2]
        self.pointer_types[id] = (sc, base_id)
        match self.type_map.get(base_id) {
          Some(base_h) => {
            let h = self.shader.types.add({
              name: None,
              inner: @moonnaga.Pointer({
                base: base_h,
                space: map_storage_class(sc),
              }),
            })
            self.type_map[id] = h
          }
          None => ()
        }
      }
    // OpConstantTrue / OpConstantFalse
    41U | 42U =>
      if inst.words.length() >= 2 {
        let ty_h = self.type_map
          .get(inst.words[0])
          .unwrap_or(@moonnaga.Handle::new(0))
        let id = inst.words[1]
        let expr_h = self.shader.const_expressions.add(
          @moonnaga.Literal(@moonnaga.Bool(inst.opcode == 41U)),
        )
        self.const_map[id] = expr_h
        self.constant_handles[id] = self.shader.constants.add({
          name: self.names.get(id),
          ty: ty_h,
          init: expr_h,
        })
      }
    // OpConstant
    43U =>
      if inst.words.length() >= 3 {
        let ty_h = self.type_map
          .get(inst.words[0])
          .unwrap_or(@moonnaga.Handle::new(0))
        let id = inst.words[1]
        let raw = inst.words[2]
        let lit = match self.shader.type_inner(ty_h) {
          @moonnaga.Scalar({ kind: @moonnaga.Float, width: 4, }) =>
            @moonnaga.F32(Float::reinterpret_from_uint(raw))
          @moonnaga.Scalar({ kind: @moonnaga.Sint, width: 4, }) =>
            @moonnaga.I32(raw.reinterpret_as_int())
          _ => @moonnaga.U32(raw)
        }
        let expr_h = self.shader.const_expressions.add(@moonnaga.Literal(lit))
        self.const_map[id] = expr_h
        self.constant_handles[id] = self.shader.constants.add({
          name: self.names.get(id),
          ty: ty_h,
          init: expr_h,
        })
      }
    _ => ()
  }
}

///|
fn SpvDecoder::eval_u32_const(self : SpvDecoder, id : UInt32) -> Int32 {
  match self.const_map.get(id) {
    Some(h) =>
      match self.shader.const_expressions.get(h) {
        @moonnaga.Literal(@moonnaga.U32(v)) => v.reinterpret_as_int()
        @moonnaga.Literal(@moonnaga.I32(v)) => v
        _ => 1
      }
    None => 1
  }
}

///|
fn SpvDecoder::decode_global_var(self : SpvDecoder, inst : RawInst) -> Unit {
  if inst.words.length() < 3 {
    return
  }
  let ptr_ty_id = inst.words[0]
  let id = inst.words[1]
  let sc = inst.words[2]
  let space = map_storage_class(sc)
  // Skip Input/Output interface variables (1U = Input, 3U = Output).
  if sc == 1U || sc == 3U {
    return
  }
  let base_ty = match self.pointer_types.get(ptr_ty_id) {
    Some((_, bid)) => self.type_map.get(bid).unwrap_or(@moonnaga.Handle::new(0))
    None => self.type_map.get(ptr_ty_id).unwrap_or(@moonnaga.Handle::new(0))
  }
  let binding : @moonnaga.ResourceBinding? = match
    (self.find_decoration(id, 34U), self.find_decoration(id, 33U)) {
    (Some(group), Some(b)) =>
      Some({
        group: group.reinterpret_as_int(),
        binding: b.reinterpret_as_int(),
      })
    _ => None
  }
  let h = self.shader.global_variables.add({
    name: self.names.get(id),
    space,
    binding,
    ty: base_ty,
    init: None,
  })
  self.global_map[id] = h
}
