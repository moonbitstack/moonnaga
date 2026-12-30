// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
fn msl_atomic_fn(fun : @moonnaga.AtomicFunction) -> String {
  match fun {
    AtomicAdd => "atomic_fetch_add_explicit"
    AtomicSubtract => "atomic_fetch_sub_explicit"
    AtomicAnd => "atomic_fetch_and_explicit"
    AtomicExclusiveOr => "atomic_fetch_xor_explicit"
    AtomicInclusiveOr => "atomic_fetch_or_explicit"
    AtomicMin => "atomic_fetch_min_explicit"
    AtomicMax => "atomic_fetch_max_explicit"
    AtomicExchange => "atomic_exchange_explicit"
    AtomicCompareExchangeWeak => "atomic_compare_exchange_weak_explicit"
  }
}

///|
fn msl_barrier_mem(kind : @moonnaga.BarrierKind) -> String {
  match kind {
    Workgroup => "mem_flags::mem_threadgroup"
    Storage => "mem_flags::mem_device"
    Texture => "mem_flags::mem_texture"
    Subgroup => "mem_flags::mem_threadgroup"
  }
}

///|
fn msl_switch_case_label(val : @moonnaga.SwitchValue) -> String {
  match val {
    I32(v) => "case " + v.to_string() + ":"
    U32(v) => "case " + v.to_string() + "u:"
    I64(v) => "case " + v.to_string() + "L:"
    U64(v) => "case " + v.to_string() + "UL:"
    Default => "default:"
  }
}

///|
fn msl_stmt(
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
        msl_stmt(shader, func, names, s, indent, out)
      }
    Store(s) =>
      out.push(
        indent +
        msl_expr(shader, func, names, s.pointer) +
        " = " +
        msl_expr(shader, func, names, s.value) +
        ";",
      )
    ImageStore(is_) => {
      let img = msl_expr(shader, func, names, is_.image)
      let coord = msl_expr(shader, func, names, is_.coordinate)
      let val = msl_expr(shader, func, names, is_.value)
      match is_.array_index {
        Some(ai) =>
          out.push(
            indent +
            img +
            ".write(" +
            val +
            ", uint2(" +
            coord +
            "), " +
            msl_expr(shader, func, names, ai) +
            ");",
          )
        None =>
          out.push(indent + img + ".write(" + val + ", uint2(" + coord + "));")
      }
    }
    Atomic(a) => {
      let ptr = msl_expr(shader, func, names, a.pointer)
      let val = msl_expr(shader, func, names, a.value)
      let res_name = "_a" + a.result.to_int().to_string()
      names.set(a.result.to_int(), res_name)
      let fn_name = msl_atomic_fn(a.fun)
      out.push(
        indent +
        "auto " +
        res_name +
        " = " +
        fn_name +
        "(&" +
        ptr +
        ", " +
        val +
        ", memory_order_relaxed);",
      )
    }
    WorkGroupUniformLoad(w) => {
      let ptr = msl_expr(shader, func, names, w.pointer)
      let res_name = "_w" + w.result.to_int().to_string()
      names.set(w.result.to_int(), res_name)
      out.push(indent + "threadgroup_barrier(mem_flags::mem_threadgroup);")
      out.push(indent + "auto " + res_name + " = " + ptr + ";")
      out.push(indent + "threadgroup_barrier(mem_flags::mem_threadgroup);")
    }
    ControlBarrier(kind) =>
      if kind == @moonnaga.Subgroup {
        out.push(indent + "simdgroup_barrier(" + msl_barrier_mem(kind) + ");")
      } else {
        out.push(indent + "threadgroup_barrier(" + msl_barrier_mem(kind) + ");")
      }
    MemoryBarrier(kind) =>
      out.push(
        indent +
        "atomic_thread_fence(" +
        msl_barrier_mem(kind) +
        ", memory_order_seq_cst);",
      )
    If(iff) => {
      out.push(
        indent + "if (" + msl_expr(shader, func, names, iff.condition) + ") {",
      )
      for s in iff.accept {
        msl_stmt(shader, func, names, s, indent + "  ", out)
      }
      if !iff.reject.is_empty() {
        out.push(indent + "} else {")
        for s in iff.reject {
          msl_stmt(shader, func, names, s, indent + "  ", out)
        }
      }
      out.push(indent + "}")
    }
    Switch(sw) => {
      out.push(
        indent + "switch (" + msl_expr(shader, func, names, sw.selector) + ") {",
      )
      for c in sw.cases {
        out.push(indent + "  " + msl_switch_case_label(c.value) + " {")
        for s in c.body {
          msl_stmt(shader, func, names, s, indent + "    ", out)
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
        msl_stmt(shader, func, names, s, indent + "  ", out)
      }
      for s in lp.continuing {
        msl_stmt(shader, func, names, s, indent + "  ", out)
      }
      match lp.break_if {
        Some(cond) =>
          out.push(
            indent +
            "  if (" +
            msl_expr(shader, func, names, cond) +
            ") { break; }",
          )
        None => ()
      }
      out.push(indent + "}")
    }
    Break => out.push(indent + "break;")
    Continue => out.push(indent + "continue;")
    Kill => out.push(indent + "discard_fragment();")
    Call(c) => {
      let callee = shader.functions.get(c.function)
      let cname = callee.name.unwrap_or("fn" + c.function.to_int().to_string())
      let args = c.arguments.map(fn(h) { msl_expr(shader, func, names, h) })
      let call_str = cname + "(" + args.join(", ") + ")"
      match c.result {
        Some(res) => {
          let rname = "_c" + res.to_int().to_string()
          names.set(res.to_int(), rname)
          out.push(indent + "auto " + rname + " = " + call_str + ";")
        }
        None => out.push(indent + call_str + ";")
      }
    }
    Return(v) =>
      match v {
        Some(h) =>
          out.push(indent + "return " + msl_expr(shader, func, names, h) + ";")
        None => out.push(indent + "return;")
      }
  }
}
