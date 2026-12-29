// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Resource and complexity limits guarding against hostile shader compilation bombs.
#derive(Eq, Debug)
pub(all) struct Limits {
  /// Maximum number of type entries in a module.
  max_types : Int32
  /// Maximum number of expressions inside a single function.
  max_expressions : Int32
  /// Maximum number of global variables.
  max_globals : Int32
  /// Maximum number of functions.
  max_functions : Int32
  /// Maximum total bytes allocated in `workgroup` address space.
  max_workgroup_bytes : Int32
  /// Maximum nesting depth of structured statements (`if`/`loop`/`switch`).
  max_nesting : Int32
  /// Maximum nesting depth of struct member types.
  max_struct_depth : Int32
}

///|
/// Standard WebGPU-aligned safety limits.
pub fn Limits::default() -> Limits {
  {
    max_types: 4096,
    max_expressions: 16384,
    max_globals: 1024,
    max_functions: 1024,
    max_workgroup_bytes: 32768,
    max_nesting: 64,
    max_struct_depth: 16,
  }
}

///|
/// A single exceeded compiler safety limit.
#derive(Eq, Debug)
pub(all) struct LimitViolation {
  kind : String
  actual : Int32
  limit : Int32
}

///|
/// Verify a module against `limits`, returning all exceeded constraints.
pub fn check_limits(
  shader : @moonnaga.Module,
  limits : Limits,
) -> Array[LimitViolation] {
  let violations : Array[LimitViolation] = []
  if shader.types.len() > limits.max_types {
    violations.push({
      kind: "max_types",
      actual: shader.types.len(),
      limit: limits.max_types,
    })
  }
  if shader.global_variables.len() > limits.max_globals {
    violations.push({
      kind: "max_globals",
      actual: shader.global_variables.len(),
      limit: limits.max_globals,
    })
  }
  if shader.functions.len() > limits.max_functions {
    violations.push({
      kind: "max_functions",
      actual: shader.functions.len(),
      limit: limits.max_functions,
    })
  }
  let mut wg_bytes : Int32 = 0
  shader.global_variables.each(fn(_, g) {
    if g.space == @moonnaga.WorkGroup {
      wg_bytes += shader.size_of(g.ty)
    }
  })
  if wg_bytes > limits.max_workgroup_bytes {
    violations.push({
      kind: "max_workgroup_bytes",
      actual: wg_bytes,
      limit: limits.max_workgroup_bytes,
    })
  }
  shader.types.each(fn(h, _) {
    let depth = struct_nesting_depth(shader, h, 0, limits.max_struct_depth + 1)
    if depth > limits.max_struct_depth {
      violations.push({
        kind: "max_struct_depth",
        actual: depth,
        limit: limits.max_struct_depth,
      })
    }
  })
  shader.functions.each(fn(_, func) {
    if func.expressions.len() > limits.max_expressions {
      violations.push({
        kind: "max_expressions",
        actual: func.expressions.len(),
        limit: limits.max_expressions,
      })
    }
    let depth = max_stmt_depth(func.body, 0)
    if depth > limits.max_nesting {
      violations.push({
        kind: "max_nesting",
        actual: depth,
        limit: limits.max_nesting,
      })
    }
  })
  violations
}

///|
fn struct_nesting_depth(
  shader : @moonnaga.Module,
  handle : @moonnaga.Handle,
  cur : Int32,
  cap : Int32,
) -> Int32 {
  if cur >= cap {
    return cur
  }
  match shader.type_inner(handle) {
    @moonnaga.Struct(s) => {
      let mut best = cur + 1
      for m in s.members {
        let d = struct_nesting_depth(shader, m.ty, cur + 1, cap)
        if d > best {
          best = d
        }
      }
      best
    }
    @moonnaga.Array(a) => struct_nesting_depth(shader, a.base, cur, cap)
    _ => cur
  }
}

///|
fn max_stmt_depth(stmts : Array[@moonnaga.Statement], cur : Int32) -> Int32 {
  let mut best = cur
  for stmt in stmts {
    let d = match stmt {
      @moonnaga.Block(inner) => max_stmt_depth(inner, cur + 1)
      @moonnaga.If(b) => {
        let a = max_stmt_depth(b.accept, cur + 1)
        let r = max_stmt_depth(b.reject, cur + 1)
        if a > r {
          a
        } else {
          r
        }
      }
      @moonnaga.Switch(sw) => {
        let mut m = cur + 1
        for c in sw.cases {
          let cd = max_stmt_depth(c.body, cur + 1)
          if cd > m {
            m = cd
          }
        }
        m
      }
      @moonnaga.Loop(lp) => {
        let b = max_stmt_depth(lp.body, cur + 1)
        let c = max_stmt_depth(lp.continuing, cur + 1)
        if b > c {
          b
        } else {
          c
        }
      }
      _ => cur
    }
    if d > best {
      best = d
    }
  }
  best
}
