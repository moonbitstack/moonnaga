// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Errors raised while decoding a SPIR-V binary module.
#derive(Eq, Debug)
pub(all) suberror SpvReadError {
  /// Input is shorter than the 20-byte SPIR-V header or not 4-byte aligned.
  Truncated
  /// First word is neither `0x07230203` (LE) nor `0x03022307` (BE).
  BadMagic(UInt32)
  /// An instruction word count is zero or runs past the end of the module.
  BadInstruction(Int32)
  /// An instruction references an out-of-range result ID (`>= bound`).
  BadBound(UInt32)
}

///|
/// One decoded raw SPIR-V instruction.
priv struct RawInst {
  opcode : UInt32
  words : Array[UInt32]
}

///|
/// Mutable state for the SPIR-V binary frontend decoder.
priv struct SpvDecoder {
  shader : @moonnaga.Module
  /// Maps SPIR-V ID -> IR type handle.
  type_map : Map[UInt32, @moonnaga.Handle]
  /// Maps SPIR-V ID -> IR constant expression handle.
  const_map : Map[UInt32, @moonnaga.Handle]
  /// Maps SPIR-V ID -> IR constant handle.
  constant_handles : Map[UInt32, @moonnaga.Handle]
  /// Maps SPIR-V ID -> IR global variable handle.
  global_map : Map[UInt32, @moonnaga.Handle]
  /// Maps SPIR-V ID -> IR function handle.
  func_map : Map[UInt32, @moonnaga.Handle]
  /// Maps SPIR-V ID -> debug name from `OpName`.
  names : Map[UInt32, String]
  /// Maps SPIR-V ID -> binding/set/builtin/stride decorations.
  decorations : Map[UInt32, Array[(UInt32, UInt32)]]
  /// Maps `(struct_id, member_idx)` -> member offset / builtin / location.
  member_decorations : Map[String, Array[(UInt32, UInt32)]]
  /// Maps SPIR-V ID -> `GLSL.std.450` ext inst import ID.
  glsl_ext_ids : Map[UInt32, Bool]
  /// Pointer type ID -> `(storage_class, base_type_id)`.
  pointer_types : Map[UInt32, (UInt32, UInt32)]
}

///|
fn SpvDecoder::new() -> SpvDecoder {
  {
    shader: @moonnaga.Module::new(),
    type_map: Map([]),
    const_map: Map([]),
    constant_handles: Map([]),
    global_map: Map([]),
    func_map: Map([]),
    names: Map([]),
    decorations: Map([]),
    member_decorations: Map([]),
    glsl_ext_ids: Map([]),
    pointer_types: Map([]),
  }
}

///|
/// Parse a SPIR-V 1.0–1.6 binary module into a `@moonnaga.Module`.
pub fn parse_spirv(bytes : Bytes) -> @moonnaga.Module raise SpvReadError {
  if bytes.length() < 20 || bytes.length() % 4 != 0 {
    raise SpvReadError::Truncated
  }
  let m0 = read_u32_le(bytes, 0)
  let big_endian = if m0 == 0x07230203U {
    false
  } else if m0 == 0x03022307U {
    true
  } else {
    raise SpvReadError::BadMagic(m0)
  }
  let word_count = bytes.length() / 4
  let words : Array[UInt32] = []
  for i in 0..<word_count {
    let w = if big_endian {
      read_u32_be(bytes, i * 4)
    } else {
      read_u32_le(bytes, i * 4)
    }
    words.push(w)
  }
  let bound = words[3]
  let insts = decode_stream(words, 5, bound)
  let dec = SpvDecoder::new()
  // Pass 1: names, decorations, ext inst imports.
  for inst in insts {
    dec.record_meta(inst)
  }
  // Pass 2: types, constants, module-scope variables.
  for inst in insts {
    dec.decode_type_or_const(inst)
  }
  // Pass 3: global variables.
  for inst in insts {
    if inst.opcode == 59U {
      dec.decode_global_var(inst)
    }
  }
  // Pass 4: functions and entry points.
  dec.decode_functions(insts)
  for inst in insts {
    if inst.opcode == 15U {
      dec.decode_entry_point(inst, insts)
    }
  }
  dec.shader
}

///|
fn read_u32_le(bytes : Bytes, off : Int32) -> UInt32 {
  bytes[off].to_uint() |
  (bytes[off + 1].to_uint() << 8) |
  (bytes[off + 2].to_uint() << 16) |
  (bytes[off + 3].to_uint() << 24)
}

///|
fn read_u32_be(bytes : Bytes, off : Int32) -> UInt32 {
  (bytes[off].to_uint() << 24) |
  (bytes[off + 1].to_uint() << 16) |
  (bytes[off + 2].to_uint() << 8) |
  bytes[off + 3].to_uint()
}

///|
fn decode_stream(
  words : Array[UInt32],
  start : Int32,
  bound : UInt32,
) -> Array[RawInst] raise SpvReadError {
  let out : Array[RawInst] = []
  let mut pos = start
  while pos < words.length() {
    let head = words[pos]
    let wc = (head >> 16).reinterpret_as_int()
    let opcode = head & 0xFFFFU
    if wc <= 0 || pos + wc > words.length() {
      raise SpvReadError::BadInstruction(pos)
    }
    let body : Array[UInt32] = []
    for k in 1..<wc {
      body.push(words[pos + k])
    }
    if opcode == 43U && body.length() >= 2 && body[1] >= bound {
      raise SpvReadError::BadBound(body[1])
    }
    out.push({ opcode, words: body, })
    pos += wc
  }
  out
}

///|
/// Decode a null-terminated UTF-8 string starting at `words[start]`.
fn decode_string(words : Array[UInt32], start : Int32) -> String {
  let buf = StringBuilder()
  let mut i = start
  while i < words.length() {
    let w = words[i]
    for shift in [0, 8, 16, 24] {
      let b = ((w >> shift) & 0xFFU).reinterpret_as_int()
      if b == 0 {
        return buf.to_string()
      }
      buf.write_char(b.unsafe_to_char())
    }
    i += 1
  }
  buf.to_string()
}
