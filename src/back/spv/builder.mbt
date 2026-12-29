// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// A word of a SPIR-V module. Everything in the format is one: instruction
/// headers, identifiers, literals and strings packed four bytes at a time.
pub type Word = UInt32

///|
/// What the writer could not translate. A back end refuses rather than emitting
/// something a driver would have to guess at.
#derive(Eq, Debug)
pub(all) struct Unsupported {
  feature : String
}

///|
pub suberror SpvError {
  Unsupported(Unsupported)
}

///|
pub fn[T] unsupported(feature : String) -> T raise SpvError {
  raise Unsupported({ feature, })
}

///|
/// Emits instructions into a growing list of words.
///
/// The format is positional: every instruction starts with a word whose high
/// half is how many words follow and whose low half is the opcode, and the
/// operands follow in the order the specification lists them. This type exists
/// so the callers can write `op_constant(ty, value)` and not count words.
pub(all) struct Builder {
  /// Everything the format puts after the declarations: global variables and
  /// functions, in the order they were written.
  words : Array[Word]
  /// The four sections that have to come first, kept apart because the format
  /// fixes their order and a type can be discovered halfway through a function.
  names : Array[Word]
  decorations : Array[Word]
  types : Array[Word]
  constants : Array[Word]
  mut bound : Word
  /// Where the code section starts: variables and functions go after the four
  /// fixed sections, which are assembled in front of this point.
  mut body_start : Int32
}

///|
pub fn Builder::new() -> Builder {
  {
    words: [0x07230203, 0x00010000, 0, 0, 0],
    names: [],
    decorations: [],
    types: [],
    constants: [],
    bound: 1,
    body_start: 0,
  }
}

///|
/// A fresh identifier. Zero means "no result" in the format, so numbering starts
/// at one and never hands it out.
pub fn Builder::next(self : Builder) -> Word {
  let id = self.bound
  self.bound = self.bound + 1
  id
}

///|
fn Builder::emit(self : Builder, opcode : Word, operands : Array[Word]) -> Unit {
  let count = operands.length() + 1
  let section = self.section_of(opcode)
  section.push((count.reinterpret_as_uint() << 16) | opcode)
  for operand in operands {
    section.push(operand)
  }
}

///|
/// Which section an instruction belongs to. The format fixes the order of the
/// sections, and an instruction that belongs to an earlier one has to be written
/// there even when it is discovered late.
fn Builder::section_of(self : Builder, opcode : Word) -> Array[Word] {
  if (opcode >= op_type_void && opcode <= op_type_function) ||
    opcode == op_type_cooperative_matrix_khr {
    self.types
  } else if opcode >= op_constant_true && opcode <= op_constant_null {
    self.constants
  } else if opcode == op_decorate || opcode == op_member_decorate {
    self.decorations
  } else if opcode == op_name || opcode == op_member_name {
    self.names
  } else {
    self.words
  }
}

///|
/// A type or another instruction whose result carries no type of its own: the
/// first operand is the result id.
fn Builder::emit_typed(
  self : Builder,
  opcode : Word,
  operands : Array[Word],
) -> Word {
  let result = self.next()
  let all = [result]
  for operand in operands {
    all.push(operand)
  }
  self.emit(opcode, all)
  result
}

///|
/// An instruction that produces a type and a result.
fn Builder::emit_result(
  self : Builder,
  opcode : Word,
  result_type : Word,
  operands : Array[Word],
) -> Word {
  let result = self.next()
  let all = [result_type, result]
  for operand in operands {
    all.push(operand)
  }
  self.emit(opcode, all)
  result
}

///|
/// An instruction whose result id was handed out earlier, which is how a global
/// is named before its declaration is written.
fn Builder::emit_result_with_id(
  self : Builder,
  opcode : Word,
  result : Word,
  result_type : Word,
  operands : Array[Word],
) -> Word {
  let all = [result_type, result]
  for operand in operands {
    all.push(operand)
  }
  self.emit(opcode, all)
  result
}

///|
/// Packs a name into the words the format uses for strings: UTF-8 bytes, four to
/// a word, zero padded, at least one word.
pub fn string_words(text : String) -> Array[Word] {
  let bytes = text.to_array()
  let words = []
  let total = bytes.length() + 1
  let mut index = 0
  while index < total {
    let mut word : UInt32 = 0
    for offset in 0..<4 {
      let position = index + offset
      let byte = if position < bytes.length() {
        bytes[position].to_int().reinterpret_as_uint()
      } else {
        0
      }
      word = word | (byte << (offset * 8).to_int())
    }
    words.push(word)
    index = index + 4
  }
  words
}

///|
/// Sets the header's version word from a version written as major * 10000 +
/// minor * 100 + patch.
pub fn Builder::set_version(self : Builder, version : Word) -> Unit {
  let major = version / 10000U
  let minor = version / 100U % 100U
  self.words[1] = (major << 16) | (minor << 8)
}

///|
pub fn Builder::start_body(self : Builder) -> Unit {
  self.body_start = self.words.length()
}

///|
pub fn Builder::to_bytes(self : Builder) -> Array[Byte] {
  let bytes = []
  let all = []
  for index in 0..<self.body_start.to_int() {
    all.push(self.words[index])
  }
  all.append(self.names)
  all.append(self.decorations)
  all.append(self.types)
  all.append(self.constants)
  for index in self.body_start.to_int()..<self.words.length() {
    all.push(self.words[index])
  }
  for index in 0..<all.length() {
    let word = if index == 3 { self.bound } else { all[index] }
    bytes.push((word & 0xFF).to_byte())
    bytes.push(((word >> 8) & 0xFF).to_byte())
    bytes.push(((word >> 16) & 0xFF).to_byte())
    bytes.push(((word >> 24) & 0xFF).to_byte())
  }
  bytes
}
