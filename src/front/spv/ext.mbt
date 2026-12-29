// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
fn SpvDecoder::record_meta(self : SpvDecoder, inst : RawInst) -> Unit {
  match inst.opcode {
    // OpName
    5U =>
      if inst.words.length() >= 2 {
        self.names[inst.words[0]] = decode_string(inst.words, 1)
      }
    // OpExtInstImport
    11U =>
      if inst.words.length() >= 2 {
        let name = decode_string(inst.words, 1)
        if name == "GLSL.std.450" {
          self.glsl_ext_ids[inst.words[0]] = true
        }
      }
    // OpDecorate
    71U =>
      if inst.words.length() >= 2 {
        let id = inst.words[0]
        let dec = inst.words[1]
        let val = if inst.words.length() >= 3 { inst.words[2] } else { 0U }
        let list = self.decorations.get(id).unwrap_or([])
        list.push((dec, val))
        self.decorations[id] = list
      }
    // OpMemberDecorate
    72U =>
      if inst.words.length() >= 3 {
        let key = inst.words[0].to_string() + ":" + inst.words[1].to_string()
        let dec = inst.words[2]
        let val = if inst.words.length() >= 4 { inst.words[3] } else { 0U }
        let list = self.member_decorations.get(key).unwrap_or([])
        list.push((dec, val))
        self.member_decorations[key] = list
      }
    _ => ()
  }
}

///|
fn SpvDecoder::find_decoration(
  self : SpvDecoder,
  id : UInt32,
  dec : UInt32,
) -> UInt32? {
  match self.decorations.get(id) {
    Some(list) => {
      for item in list {
        if item.0 == dec {
          return Some(item.1)
        }
      }
      None
    }
    None => None
  }
}

///|
fn SpvDecoder::find_member_decoration(
  self : SpvDecoder,
  struct_id : UInt32,
  member_idx : Int32,
  dec : UInt32,
) -> UInt32? {
  let key = struct_id.to_string() + ":" + member_idx.to_string()
  match self.member_decorations.get(key) {
    Some(list) => {
      for item in list {
        if item.0 == dec {
          return Some(item.1)
        }
      }
      None
    }
    None => None
  }
}

///|
fn map_glsl_math(ext_num : UInt32) -> @moonnaga.MathFunction? {
  match ext_num {
    1U => Some(@moonnaga.Round)
    3U => Some(@moonnaga.Trunc)
    4U => Some(@moonnaga.Abs)
    6U => Some(@moonnaga.Sign)
    8U => Some(@moonnaga.Floor)
    9U => Some(@moonnaga.Ceil)
    10U => Some(@moonnaga.Fract)
    11U => Some(@moonnaga.Radians)
    12U => Some(@moonnaga.Degrees)
    13U => Some(@moonnaga.Sin)
    14U => Some(@moonnaga.Cos)
    15U => Some(@moonnaga.Tan)
    16U => Some(@moonnaga.Asin)
    17U => Some(@moonnaga.Acos)
    18U => Some(@moonnaga.Atan)
    25U => Some(@moonnaga.Atan2)
    26U => Some(@moonnaga.Pow)
    27U => Some(@moonnaga.Exp)
    28U => Some(@moonnaga.Log)
    29U => Some(@moonnaga.Exp2)
    30U => Some(@moonnaga.Log2)
    31U => Some(@moonnaga.Sqrt)
    32U => Some(@moonnaga.InverseSqrt)
    37U => Some(@moonnaga.Min)
    40U => Some(@moonnaga.Max)
    43U => Some(@moonnaga.Clamp)
    46U => Some(@moonnaga.Mix)
    48U => Some(@moonnaga.Step)
    49U => Some(@moonnaga.SmoothStep)
    50U => Some(@moonnaga.Fma)
    66U => Some(@moonnaga.Length)
    67U => Some(@moonnaga.Distance)
    68U => Some(@moonnaga.Cross)
    69U => Some(@moonnaga.Normalize)
    71U => Some(@moonnaga.Reflect)
    _ => None
  }
}

///|
fn map_storage_class(sc : UInt32) -> @moonnaga.AddressSpace {
  match sc {
    0U => @moonnaga.Handle
    2U => @moonnaga.Uniform
    3U => @moonnaga.Private
    4U => @moonnaga.WorkGroup
    7U => @moonnaga.Function
    9U => @moonnaga.PushConstant
    12U => @moonnaga.Storage(@moonnaga.ReadWrite)
    _ => @moonnaga.Private
  }
}

///|
fn map_builtin(b : UInt32) -> @moonnaga.BuiltIn {
  match b {
    0U => @moonnaga.Position(false)
    1U => @moonnaga.PointSize
    15U => @moonnaga.FragDepth
    17U => @moonnaga.FrontFacing
    24U => @moonnaga.NumWorkgroups
    25U => @moonnaga.WorkgroupSize
    26U => @moonnaga.WorkgroupId
    27U => @moonnaga.LocalInvocationId
    28U => @moonnaga.GlobalInvocationId
    29U => @moonnaga.LocalInvocationIndex
    42U => @moonnaga.VertexIndex
    43U => @moonnaga.InstanceIndex
    _ => @moonnaga.GlobalInvocationId
  }
}
