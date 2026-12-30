// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
fn hlsl_switch_case_label(val : @moonnaga.SwitchValue) -> String {
  match val {
    I32(v) => "case " + v.to_string() + ":"
    U32(v) => "case " + v.to_string() + "u:"
    I64(v) => "case " + v.to_string() + "L:"
    U64(v) => "case " + v.to_string() + "UL:"
    Default => "default:"
  }
}

///|
fn hlsl_atomic_stmt(
  fun : @moonnaga.AtomicFunction,
  ptr : String,
  val : String,
  res_name : String,
  indent : String,
  out : Array[String],
) -> Unit {
  out.push(indent + "uint " + res_name + ";")
  match fun {
    AtomicAdd =>
      out.push(
        indent + "InterlockedAdd(" + ptr + ", " + val + ", " + res_name + ");",
      )
    AtomicSubtract =>
      out.push(
        indent +
        "InterlockedAdd(" +
        ptr +
        ", -(" +
        val +
        "), " +
        res_name +
        ");",
      )
    AtomicAnd =>
      out.push(
        indent + "InterlockedAnd(" + ptr + ", " + val + ", " + res_name + ");",
      )
    AtomicExclusiveOr =>
      out.push(
        indent + "InterlockedXor(" + ptr + ", " + val + ", " + res_name + ");",
      )
    AtomicInclusiveOr =>
      out.push(
        indent + "InterlockedOr(" + ptr + ", " + val + ", " + res_name + ");",
      )
    AtomicMin =>
      out.push(
        indent + "InterlockedMin(" + ptr + ", " + val + ", " + res_name + ");",
      )
    AtomicMax =>
      out.push(
        indent + "InterlockedMax(" + ptr + ", " + val + ", " + res_name + ");",
      )
    AtomicExchange =>
      out.push(
        indent +
        "InterlockedExchange(" +
        ptr +
        ", " +
        val +
        ", " +
        res_name +
        ");",
      )
    AtomicCompareExchangeWeak =>
      out.push(
        indent +
        "InterlockedCompareExchange(" +
        ptr +
        ", 0, " +
        val +
        ", " +
        res_name +
        ");",
      )
  }
}

///|
fn hlsl_stmt(
  shader : @moonnaga.Module,
  func : @moonnaga.Function,
  names : Map[Int32, String],
  stmt : @moonnaga.Statement,
  indent : String,
  out : Array[String],
) -> Unit {
  match stmt {
    Emit(_) => ()
    Block(stmts) =>
      for s in stmts {
        hlsl_stmt(shader, func, names, s, indent, out)
      }
    Store(s) =>
      out.push(
        indent +
        hlsl_expr(shader, func, names, s.pointer) +
        " = " +
        hlsl_expr(shader, func, names, s.value) +
        ";",
      )
    ImageStore(is_) => {
      let img = hlsl_expr(shader, func, names, is_.image)
      let coord = hlsl_expr(shader, func, names, is_.coordinate)
      let val = hlsl_expr(shader, func, names, is_.value)
      out.push(indent + img + "[" + coord + "] = " + val + ";")
    }
    Atomic(a) => {
      let ptr = hlsl_expr(shader, func, names, a.pointer)
      let val = hlsl_expr(shader, func, names, a.value)
      let res_name = "_a" + a.result.to_int().to_string()
      names.set(a.result.to_int(), res_name)
      hlsl_atomic_stmt(a.fun, ptr, val, res_name, indent, out)
    }
    WorkGroupUniformLoad(w) => {
      let ptr = hlsl_expr(shader, func, names, w.pointer)
      let res_name = "_w" + w.result.to_int().to_string()
      names.set(w.result.to_int(), res_name)
      out.push(indent + "GroupMemoryBarrierWithGroupSync();")
      out.push(indent + "uint " + res_name + " = " + ptr + ";")
      out.push(indent + "GroupMemoryBarrierWithGroupSync();")
    }
    ControlBarrier(kind) =>
      match kind {
        Storage | Texture =>
          out.push(indent + "AllMemoryBarrierWithGroupSync();")
        _ => out.push(indent + "GroupMemoryBarrierWithGroupSync();")
      }
    MemoryBarrier(kind) =>
      match kind {
        Storage | Texture => out.push(indent + "DeviceMemoryBarrier();")
        _ => out.push(indent + "GroupMemoryBarrier();")
      }
    If(iff) => {
      out.push(
        indent + "if (" + hlsl_expr(shader, func, names, iff.condition) + ") {",
      )
      for s in iff.accept {
        hlsl_stmt(shader, func, names, s, indent + "  ", out)
      }
      if !iff.reject.is_empty() {
        out.push(indent + "} else {")
        for s in iff.reject {
          hlsl_stmt(shader, func, names, s, indent + "  ", out)
        }
      }
      out.push(indent + "}")
    }
    Switch(sw) => {
      out.push(
        indent +
        "switch (" +
        hlsl_expr(shader, func, names, sw.selector) +
        ") {",
      )
      for c in sw.cases {
        out.push(indent + "  " + hlsl_switch_case_label(c.value) + " {")
        for s in c.body {
          hlsl_stmt(shader, func, names, s, indent + "    ", out)
        }
        if !c.fall_through {
          out.push(indent + "    break;")
        }
        out.push(indent + "  }")
      }
      out.push(indent + "}")
    }
    Loop(lp) => {
      out.push(indent + "while (true) {")
      for s in lp.body {
        hlsl_stmt(shader, func, names, s, indent + "  ", out)
      }
      for s in lp.continuing {
        hlsl_stmt(shader, func, names, s, indent + "  ", out)
      }
      match lp.break_if {
        Some(cond) =>
          out.push(
            indent +
            "  if (" +
            hlsl_expr(shader, func, names, cond) +
            ") { break; }",
          )
        None => ()
      }
      out.push(indent + "}")
    }
    Break => out.push(indent + "break;")
    Continue => out.push(indent + "continue;")
    Kill => out.push(indent + "discard;")
    Call(c) => {
      let callee = shader.functions.get(c.function)
      let cname = callee.name.unwrap_or("fn" + c.function.to_int().to_string())
      let args = c.arguments.map(fn(h) { hlsl_expr(shader, func, names, h) })
      let call_str = cname + "(" + args.join(", ") + ")"
      match c.result {
        Some(res) => {
          let rname = "_c" + res.to_int().to_string()
          names.set(res.to_int(), rname)
          out.push(indent + "/* auto */ " + rname + " = " + call_str + ";")
        }
        None => out.push(indent + call_str + ";")
      }
    }
    Return(v) =>
      match v {
        Some(h) =>
          out.push(indent + "return " + hlsl_expr(shader, func, names, h) + ";")
        None => out.push(indent + "return;")
      }
  }
}
