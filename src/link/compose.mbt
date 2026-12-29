// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Errors raised while linking multiple shader modules.
#derive(Eq, Debug)
pub(all) suberror LinkError {
  /// Two modules define different resources at the same `@group`/`@binding`.
  BindingConflict(Int32, Int32)
  /// Two modules declare entry points with the same name.
  DuplicateEntry(String)
}

///|
/// Link multiple `@moonnaga.Module` units into a single combined module.
///
/// Remaps all type, constant, override, global variable, and function handles
/// consistently, detects `@group`/`@binding` slot collisions, and rejects
/// duplicate entry point names.
pub fn link_modules(
  modules : Array[@moonnaga.Module],
) -> @moonnaga.Module raise LinkError {
  let out = @moonnaga.Module::new()
  let used_bindings : Map[String, String] = Map([])
  let used_entries : Map[String, Bool] = Map([])
  for src in modules {
    let ty_off = out.types.len()
    let cexpr_off = out.const_expressions.len()
    let const_off = out.constants.len()
    let over_off = out.overrides.len()
    let global_off = out.global_variables.len()
    let fn_off = out.functions.len()
    let rt = fn(h : @moonnaga.Handle) -> @moonnaga.Handle {
      @moonnaga.Handle::new(h.to_int() + ty_off)
    }
    let rc = fn(h : @moonnaga.Handle) -> @moonnaga.Handle {
      @moonnaga.Handle::new(h.to_int() + cexpr_off)
    }
    let rconst = fn(h : @moonnaga.Handle) -> @moonnaga.Handle {
      @moonnaga.Handle::new(h.to_int() + const_off)
    }
    let rover = fn(h : @moonnaga.Handle) -> @moonnaga.Handle {
      @moonnaga.Handle::new(h.to_int() + over_off)
    }
    let rg = fn(h : @moonnaga.Handle) -> @moonnaga.Handle {
      @moonnaga.Handle::new(h.to_int() + global_off)
    }
    let rf = fn(h : @moonnaga.Handle) -> @moonnaga.Handle {
      @moonnaga.Handle::new(h.to_int() + fn_off)
    }
    src.types.each(fn(_, t) {
      ignore(
        out.types.add({ name: t.name, inner: remap_type_inner(t.inner, rt), }),
      )
    })
    src.const_expressions.each(fn(_, e) {
      ignore(
        out.const_expressions.add(remap_expr(e, rt, rc, rconst, rover, rg, rf)),
      )
    })
    src.constants.each(fn(_, c) {
      ignore(
        out.constants.add({ name: c.name, ty: rt(c.ty), init: rc(c.init), }),
      )
    })
    src.overrides.each(fn(_, o) {
      ignore(
        out.overrides.add({ name: o.name, ty: rt(o.ty), init: o.init.map(rc), }),
      )
    })
    for gi in 0..<src.global_variables.len() {
      let g = src.global_variables.get(@moonnaga.Handle::new(gi))
      match g.binding {
        Some(rb) => {
          let key = rb.group.to_string() + ":" + rb.binding.to_string()
          let gname = g.name.unwrap_or("")
          match used_bindings.get(key) {
            Some(_) => raise LinkError::BindingConflict(rb.group, rb.binding)
            None => used_bindings[key] = gname
          }
        }
        None => ()
      }
      ignore(
        out.global_variables.add({
          name: g.name,
          space: g.space,
          binding: g.binding,
          ty: rt(g.ty),
          init: g.init.map(rc),
        }),
      )
    }
    src.functions.each(fn(_, f) {
      ignore(out.functions.add(remap_func(f, rt, rconst, rover, rg, rf)))
    })
    for ep in src.entry_points {
      if used_entries.contains(ep.name) {
        raise LinkError::DuplicateEntry(ep.name)
      }
      used_entries[ep.name] = true
      out.entry_points.push({
        name: ep.name,
        stage: ep.stage,
        early_depth_test: ep.early_depth_test,
        workgroup_size: ep.workgroup_size,
        workgroup_size_overrides: ep.workgroup_size_overrides.map(fn(o) {
          o.map(rover)
        }),
        function: rf(ep.function),
      })
    }
  }
  out
}

///|
fn remap_type_inner(
  inner : @moonnaga.TypeInner,
  rt : (@moonnaga.Handle) -> @moonnaga.Handle,
) -> @moonnaga.TypeInner {
  match inner {
    @moonnaga.Pointer(p) =>
      @moonnaga.Pointer({ base: rt(p.base), space: p.space, })
    @moonnaga.Array(a) =>
      @moonnaga.Array({ base: rt(a.base), size: a.size, stride: a.stride, })
    @moonnaga.BindingArray(b) =>
      @moonnaga.BindingArray({ base: rt(b.base), size: b.size, })
    @moonnaga.Struct(s) =>
      @moonnaga.Struct({
        members: s.members.map(fn(m) {
          {
            name: m.name,
            ty: rt(m.ty),
            binding: m.binding,
            offset: m.offset,
            interpolate: m.interpolate,
          }
        }),
        span: s.span,
      })
    other => other
  }
}

///|
fn remap_expr(
  expr : @moonnaga.Expression,
  rt : (@moonnaga.Handle) -> @moonnaga.Handle,
  _rc : (@moonnaga.Handle) -> @moonnaga.Handle,
  rconst : (@moonnaga.Handle) -> @moonnaga.Handle,
  rover : (@moonnaga.Handle) -> @moonnaga.Handle,
  rg : (@moonnaga.Handle) -> @moonnaga.Handle,
  rf : (@moonnaga.Handle) -> @moonnaga.Handle,
) -> @moonnaga.Expression {
  match expr {
    @moonnaga.Constant(h) => @moonnaga.Constant(rconst(h))
    @moonnaga.Override(h) => @moonnaga.Override(rover(h))
    @moonnaga.ZeroValue(h) => @moonnaga.ZeroValue(rt(h))
    @moonnaga.Compose(c) =>
      @moonnaga.Compose({ ty: rt(c.ty), components: c.components, })
    @moonnaga.GlobalVariable(h) => @moonnaga.GlobalVariable(rg(h))
    @moonnaga.CallResult(h) => @moonnaga.CallResult(rf(h))
    @moonnaga.AtomicResult(a) =>
      @moonnaga.AtomicResult({ ty: rt(a.ty), comparison: a.comparison, })
    other => other
  }
}

///|
fn remap_func(
  f : @moonnaga.Function,
  rt : (@moonnaga.Handle) -> @moonnaga.Handle,
  rconst : (@moonnaga.Handle) -> @moonnaga.Handle,
  rover : (@moonnaga.Handle) -> @moonnaga.Handle,
  rg : (@moonnaga.Handle) -> @moonnaga.Handle,
  rf : (@moonnaga.Handle) -> @moonnaga.Handle,
) -> @moonnaga.Function {
  let locals : @moonnaga.Arena[@moonnaga.LocalVariable] = @moonnaga.Arena::new()
  f.local_variables.each(fn(_, lv) {
    ignore(locals.add({ name: lv.name, ty: rt(lv.ty), init: lv.init, }))
  })
  let exprs : @moonnaga.Arena[@moonnaga.Expression] = @moonnaga.Arena::new()
  let id = fn(h : @moonnaga.Handle) -> @moonnaga.Handle { h }
  f.expressions.each(fn(_, e) {
    ignore(exprs.add(remap_expr(e, rt, id, rconst, rover, rg, rf)))
  })
  let body = f.body.map(fn(s) { remap_stmt(s, rf) })
  {
    name: f.name,
    arguments: f.arguments.map(fn(a) {
      {
        name: a.name,
        ty: rt(a.ty),
        binding: a.binding,
        interpolate: a.interpolate,
      }
    }),
    result: {
      ty: f.result.ty.map(rt),
      binding: f.result.binding,
      interpolate: f.result.interpolate,
    },
    local_variables: locals,
    expressions: exprs,
    named_expressions: f.named_expressions,
    expr_types: f.expr_types.map(rt),
    expr_spaces: f.expr_spaces,
    body,
  }
}

///|
fn remap_stmt(
  stmt : @moonnaga.Statement,
  rf : (@moonnaga.Handle) -> @moonnaga.Handle,
) -> @moonnaga.Statement {
  match stmt {
    @moonnaga.Call(c) =>
      @moonnaga.Call({
        function: rf(c.function),
        arguments: c.arguments,
        result: c.result,
      })
    @moonnaga.Block(inner) =>
      @moonnaga.Block(inner.map(fn(s) { remap_stmt(s, rf) }))
    @moonnaga.If(b) =>
      @moonnaga.If({
        condition: b.condition,
        accept: b.accept.map(fn(s) { remap_stmt(s, rf) }),
        reject: b.reject.map(fn(s) { remap_stmt(s, rf) }),
      })
    @moonnaga.Switch(sw) =>
      @moonnaga.Switch({
        selector: sw.selector,
        cases: sw.cases.map(fn(c) {
          {
            value: c.value,
            body: c.body.map(fn(s) { remap_stmt(s, rf) }),
            fall_through: c.fall_through,
          }
        }),
      })
    @moonnaga.Loop(lp) =>
      @moonnaga.Loop({
        body: lp.body.map(fn(s) { remap_stmt(s, rf) }),
        continuing: lp.continuing.map(fn(s) { remap_stmt(s, rf) }),
        break_if: lp.break_if,
      })
    other => other
  }
}
