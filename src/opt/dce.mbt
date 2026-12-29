// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Dead-code elimination pass removing functions unreachable from any entry point.
pub struct DcePass {}

///|
/// Create a `DcePass`.
pub fn DcePass::new() -> DcePass {
  DcePass::{ }
}

///|
pub impl IrPass for DcePass with fn name(_self) {
  "dce"
}

///|
pub impl IrPass for DcePass with fn run(_self, shader) {
  eliminate_dead_functions(shader)
}

///|
/// Return a new module containing only functions reachable from `entry_points`.
pub fn eliminate_dead_functions(shader : @moonnaga.Module) -> @moonnaga.Module {
  let nfuncs = shader.functions.len()
  let reachable : Array[Bool] = Array::make(nfuncs, false)
  let worklist : Array[Int32] = []
  for ep in shader.entry_points {
    let fi = ep.function.to_int()
    if fi >= 0 && fi < nfuncs && !reachable[fi] {
      reachable[fi] = true
      worklist.push(fi)
    }
  }
  let mut cursor = 0
  while cursor < worklist.length() {
    let fi = worklist[cursor]
    cursor += 1
    let func = shader.functions.get(@moonnaga.Handle::new(fi))
    collect_called_functions(func.body, reachable, worklist, nfuncs)
  }
  let (kept_funcs, remap) = shader.functions.compact(fn(h, _) {
    let i = h.to_int()
    i >= 0 && i < nfuncs && reachable[i]
  })
  // Remap Call / CallResult handles inside surviving functions.
  kept_funcs.each(fn(_, func) {
    remap_call_exprs(func, remap)
    remap_call_stmts(func.body, remap)
  })
  let new_entries : Array[@moonnaga.EntryPoint] = []
  for ep in shader.entry_points {
    let old_i = ep.function.to_int()
    let new_i = if old_i >= 0 && old_i < remap.length() {
      remap[old_i]
    } else {
      -1
    }
    if new_i >= 0 {
      new_entries.push({
        name: ep.name,
        stage: ep.stage,
        early_depth_test: ep.early_depth_test,
        workgroup_size: ep.workgroup_size,
        workgroup_size_overrides: ep.workgroup_size_overrides,
        function: @moonnaga.Handle::new(new_i),
      })
    }
  }
  {
    types: shader.types,
    constants: shader.constants,
    overrides: shader.overrides,
    global_variables: shader.global_variables,
    functions: kept_funcs,
    entry_points: new_entries,
    const_expressions: shader.const_expressions,
    special_types: shader.special_types,
  }
}

///|
fn collect_called_functions(
  stmts : Array[@moonnaga.Statement],
  reachable : Array[Bool],
  worklist : Array[Int32],
  nfuncs : Int32,
) -> Unit {
  for stmt in stmts {
    match stmt {
      @moonnaga.Call(c) => {
        let target = c.function.to_int()
        if target >= 0 && target < nfuncs && !reachable[target] {
          reachable[target] = true
          worklist.push(target)
        }
      }
      @moonnaga.Block(inner) =>
        collect_called_functions(inner, reachable, worklist, nfuncs)
      @moonnaga.If(b) => {
        collect_called_functions(b.accept, reachable, worklist, nfuncs)
        collect_called_functions(b.reject, reachable, worklist, nfuncs)
      }
      @moonnaga.Switch(sw) =>
        for case in sw.cases {
          collect_called_functions(case.body, reachable, worklist, nfuncs)
        }
      @moonnaga.Loop(lp) => {
        collect_called_functions(lp.body, reachable, worklist, nfuncs)
        collect_called_functions(lp.continuing, reachable, worklist, nfuncs)
      }
      _ => ()
    }
  }
}

///|
fn remap_call_exprs(func : @moonnaga.Function, remap : Array[Int32]) -> Unit {
  for i in 0..<func.expressions.len() {
    let h = @moonnaga.Handle::new(i)
    match func.expressions.get(h) {
      @moonnaga.CallResult(target) => {
        let ti = target.to_int()
        if ti >= 0 && ti < remap.length() && remap[ti] >= 0 {
          func.expressions.set(
            h,
            @moonnaga.CallResult(@moonnaga.Handle::new(remap[ti])),
          )
        }
      }
      _ => ()
    }
  }
}

///|
fn remap_call_stmts(
  stmts : Array[@moonnaga.Statement],
  remap : Array[Int32],
) -> Unit {
  for i in 0..<stmts.length() {
    match stmts[i] {
      @moonnaga.Call(c) => {
        let ti = c.function.to_int()
        if ti >= 0 && ti < remap.length() && remap[ti] >= 0 {
          stmts[i] = @moonnaga.Call({
            function: @moonnaga.Handle::new(remap[ti]),
            arguments: c.arguments,
            result: c.result,
          })
        }
      }
      @moonnaga.Block(inner) => remap_call_stmts(inner, remap)
      @moonnaga.If(b) => {
        remap_call_stmts(b.accept, remap)
        remap_call_stmts(b.reject, remap)
      }
      @moonnaga.Switch(sw) =>
        for case in sw.cases {
          remap_call_stmts(case.body, remap)
        }
      @moonnaga.Loop(lp) => {
        remap_call_stmts(lp.body, remap)
        remap_call_stmts(lp.continuing, remap)
      }
      _ => ()
    }
  }
}
