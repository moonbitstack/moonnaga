// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
fn Writer::write_emit(
  self : Writer,
  frame : Frame,
  handle : @moonnaga.Handle,
) -> Unit {
  match self.written.get(handle.to_int()) {
    Some(_) => return
    None => ()
  }
  match self.expr_names.get(handle.to_int()) {
    Some(name) => {
      let text = self.expr_text_unrecorded(frame, handle)
      self.line("let " + name + " = " + text + ";")
      self.written[handle.to_int()] = true
    }
    None =>
      match frame.function.expressions.get(handle) {
        @moonnaga.Math(_)
        | @moonnaga.ImageSample(_)
        | @moonnaga.ImageLoad(_)
        | @moonnaga.ImageQuery(_)
        | @moonnaga.Relational(_)
        | @moonnaga.Derivative(_)
        | @moonnaga.ArrayLength(_) => {
          let name = self.temp()
          let text = self.expr_text_unrecorded(frame, handle)
          self.expr_names[handle.to_int()] = name
          self.written[handle.to_int()] = true
          self.line("let " + name + " = " + text + ";")
        }
        _ => ()
      }
  }
}

///|
fn Writer::expr_text_unrecorded(
  self : Writer,
  frame : Frame,
  handle : @moonnaga.Handle,
) -> String {
  let name = self.expr_names.get(handle.to_int())
  self.expr_names.remove(handle.to_int().to_int())
  let text = self.expr_text(frame, handle)
  match name {
    Some(name) => self.expr_names[handle.to_int()] = name
    None => ()
  }
  text
}

///|
fn atomic_name(fun : @moonnaga.AtomicFunction) -> String {
  match fun {
    @moonnaga.AtomicAdd => "atomicAdd"
    @moonnaga.AtomicSubtract => "atomicSub"
    @moonnaga.AtomicAnd => "atomicAnd"
    @moonnaga.AtomicExclusiveOr => "atomicXor"
    @moonnaga.AtomicInclusiveOr => "atomicOr"
    @moonnaga.AtomicMin => "atomicMin"
    @moonnaga.AtomicMax => "atomicMax"
    @moonnaga.AtomicExchange => "atomicExchange"
    @moonnaga.AtomicCompareExchangeWeak => "atomicCompareExchangeWeak"
  }
}

///|
fn ends_in_jump(body : Array[@moonnaga.Statement]) -> Bool {
  if body.is_empty() {
    return false
  }
  match body[body.length() - 1] {
    @moonnaga.Return(_)
    | @moonnaga.Kill
    | @moonnaga.Break
    | @moonnaga.Continue => true
    _ => false
  }
}

///|
fn parenthesized(text : String) -> String {
  if text.has_prefix("(") && text.has_suffix(")") {
    text
  } else {
    "(" + text + ")"
  }
}
