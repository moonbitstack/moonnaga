// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Kind of GPU resource bound at a `@group(g) @binding(b)` slot.
#derive(Eq, Debug)
pub(all) enum ResourceKind {
  UniformBuffer
  StorageBuffer(@moonnaga.StorageAccess)
  Texture(@moonnaga.ImageDimension, Bool)
  Sampler(Bool)
}

///|
/// Full pipeline binding descriptor for one `@group(g) @binding(b)` global.
#derive(Eq, Debug)
pub(all) struct BindingDescriptor {
  name : String
  group : Int32
  binding : Int32
  kind : ResourceKind
  min_binding_size : Int32
}

///|
/// One vertex input or fragment output location/builtin interface item.
#derive(Eq, Debug)
pub(all) struct StageInterface {
  name : String
  binding : @moonnaga.Binding
  type_name : String
}

///|
/// Reflection summary for a single shader entry point.
#derive(Debug)
pub(all) struct EntryReflection {
  name : String
  stage : @moonnaga.ShaderStage
  workgroup_size : Array[Int32]
  workgroup_memory_bytes : Int32
  bindings : Array[BindingDescriptor]
  inputs : Array[StageInterface]
  output : StageInterface?
}

///|
/// Full reflection summary for a compiled `@moonnaga.Module`.
#derive(Debug)
pub(all) struct ModuleReflection {
  entries : Array[EntryReflection]
  bindings : Array[BindingDescriptor]
  overrides : Array[String]
  structs : Array[StructLayout]
}

///|
/// Reflect bindings, stage interfaces, workgroup memory, overrides, and struct
/// layouts for a module.
pub fn reflect_module(shader : @moonnaga.Module) -> ModuleReflection {
  let bindings : Array[BindingDescriptor] = []
  let mut wg_bytes : Int32 = 0
  shader.global_variables.each(fn(h, g) {
    if g.space == @moonnaga.WorkGroup {
      wg_bytes += @opt.compute_layout(shader, g.ty, @opt.Std430).size
    }
    match g.binding {
      Some(rb) => {
        let kind = classify_resource(shader, g)
        let rule = match g.space {
          @moonnaga.Uniform => @opt.Std140
          _ => @opt.Std430
        }
        let min_size = @opt.compute_layout(shader, g.ty, rule).size
        bindings.push({
          name: g.name.unwrap_or("global" + h.to_int().to_string()),
          group: rb.group,
          binding: rb.binding,
          kind,
          min_binding_size: min_size,
        })
      }
      None => ()
    }
  })
  let overrides : Array[String] = []
  shader.overrides.each(fn(_, o) { overrides.push(o.name) })
  let structs : Array[StructLayout] = []
  shader.types.each(fn(h, _) {
    match reflect_struct(shader, h, @opt.Std140) {
      Some(sl) => structs.push(sl)
      None => ()
    }
  })
  let entries : Array[EntryReflection] = []
  for ep in shader.entry_points {
    let func = shader.functions.get(ep.function)
    let inputs : Array[StageInterface] = []
    for arg in func.arguments {
      match arg.binding {
        Some(b) =>
          inputs.push({
            name: arg.name.unwrap_or("arg"),
            binding: b,
            type_name: shader.type_name(arg.ty),
          })
        None => ()
      }
    }
    let output : StageInterface? = match func.result.binding {
      Some(b) =>
        match func.result.ty {
          Some(ty) =>
            Some({
              name: "return",
              binding: b,
              type_name: shader.type_name(ty),
            })
          None => None
        }
      None => None
    }
    let used_globals = collect_used_globals(shader, ep.function)
    let ep_bindings : Array[BindingDescriptor] = []
    for bd in bindings {
      if used_globals.contains(bd.name) {
        ep_bindings.push(bd)
      }
    }
    entries.push({
      name: ep.name,
      stage: ep.stage,
      workgroup_size: ep.workgroup_size,
      workgroup_memory_bytes: wg_bytes,
      bindings: ep_bindings,
      inputs,
      output,
    })
  }
  { entries, bindings, overrides, structs, }
}

///|
fn classify_resource(
  shader : @moonnaga.Module,
  g : @moonnaga.GlobalVariable,
) -> ResourceKind {
  match g.space {
    @moonnaga.Uniform => UniformBuffer
    @moonnaga.Storage(access) => StorageBuffer(access)
    _ =>
      match shader.type_inner(g.ty) {
        @moonnaga.Image(img) => Texture(img.dim, img.arrayed)
        @moonnaga.Sampler(s) => Sampler(s.comparison)
        _ => UniformBuffer
      }
  }
}

///|
fn collect_used_globals(
  shader : @moonnaga.Module,
  entry_fn : @moonnaga.Handle,
) -> Map[String, Bool] {
  let used : Map[String, Bool] = Map([])
  let visited : Map[Int32, Bool] = Map([])
  let stack : Array[Int32] = [entry_fn.to_int()]
  while !stack.is_empty() {
    let fi = stack.pop().unwrap()
    if visited.contains(fi) || fi < 0 || fi >= shader.functions.len() {
      continue
    }
    visited[fi] = true
    let func = shader.functions.get(@moonnaga.Handle::new(fi))
    func.expressions.each(fn(_, expr) {
      match expr {
        @moonnaga.GlobalVariable(gh) => {
          let g = shader.global_variables.get(gh)
          let name = g.name.unwrap_or("global" + gh.to_int().to_string())
          used[name] = true
        }
        @moonnaga.CallResult(target) => stack.push(target.to_int())
        _ => ()
      }
    })
    scan_call_targets(func.body, stack)
  }
  used
}

///|
fn scan_call_targets(
  stmts : Array[@moonnaga.Statement],
  stack : Array[Int32],
) -> Unit {
  for stmt in stmts {
    match stmt {
      @moonnaga.Call(c) => stack.push(c.function.to_int())
      @moonnaga.Block(inner) => scan_call_targets(inner, stack)
      @moonnaga.If(b) => {
        scan_call_targets(b.accept, stack)
        scan_call_targets(b.reject, stack)
      }
      @moonnaga.Switch(sw) =>
        for case in sw.cases {
          scan_call_targets(case.body, stack)
        }
      @moonnaga.Loop(lp) => {
        scan_call_targets(lp.body, stack)
        scan_call_targets(lp.continuing, stack)
      }
      _ => ()
    }
  }
}
