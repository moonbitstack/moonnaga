// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Legalization pass ensuring switch cases do not implicitly fall through.
pub struct LegalizePass {}

///|
/// Create a `LegalizePass`.
pub fn LegalizePass::new() -> LegalizePass {
  LegalizePass::{ }
}

///|
pub impl IrPass for LegalizePass with fn name(_self) {
  "legalize"
}

///|
pub impl IrPass for LegalizePass with fn run(_self, shader) {
  shader.functions.each(fn(_, func) { legalize_stmts(func.body) })
  shader
}

///|
fn legalize_stmts(stmts : Array[@moonnaga.Statement]) -> Unit {
  for i in 0..<stmts.length() {
    match stmts[i] {
      @moonnaga.Block(inner) => legalize_stmts(inner)
      @moonnaga.If(b) => {
        legalize_stmts(b.accept)
        legalize_stmts(b.reject)
      }
      @moonnaga.Loop(lp) => {
        legalize_stmts(lp.body)
        legalize_stmts(lp.continuing)
      }
      @moonnaga.Switch(sw) => {
        let fixed : Array[@moonnaga.SwitchCase] = []
        for c in sw.cases {
          legalize_stmts(c.body)
          let body = c.body
          if c.fall_through {
            body.push(@moonnaga.Break)
          }
          fixed.push({ value: c.value, body, fall_through: false, })
        }
        stmts[i] = @moonnaga.Switch({ selector: sw.selector, cases: fixed, })
      }
      _ => ()
    }
  }
}
