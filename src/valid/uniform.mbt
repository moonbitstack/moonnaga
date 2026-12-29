// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// A WGSL §14 uniformity violation where a collective or derivative operation
/// executes inside non-uniform control flow.
#derive(Eq, Debug)
pub(all) struct UniformityIssue {
  function_name : String
  operation : String
  reason : String
}

///|
/// Run WGSL §14 control-flow and data-flow uniformity analysis over a module.
///
/// Tracks per-expression uniformity (invocation-dependent builtins such as
/// `local_invocation_id`, `global_invocation_id`, `subgroup_invocation_id`,
/// `position`, and mutable storage/function loads taint expressions as
/// non-uniform) and reports any `workgroupBarrier`, `storageBarrier`,
/// `textureBarrier`, `workgroupUniformLoad`, implicit-LOD `textureSample`, or
/// derivative (`dpdx`/`dpdy`/`fwidth`) reached under non-uniform control flow.
pub fn check_uniformity(shader : @moonnaga.Module) -> Array[UniformityIssue] {
  let issues : Array[UniformityIssue] = []
  shader.functions.each(fn(_, func) {
    let fname = match func.name {
      Some(n) => n
      None => "<anonymous>"
    }
    let non_uniform = analyze_expr_uniformity(shader, func)
    walk_uniform_stmts(fname, func, non_uniform, func.body, false, issues)
  })
  issues
}

///|
fn is_non_uniform_builtin(builtin : @moonnaga.BuiltIn) -> Bool {
  match builtin {
    @moonnaga.LocalInvocationId
    | @moonnaga.GlobalInvocationId
    | @moonnaga.LocalInvocationIndex
    | @moonnaga.SubgroupInvocationId
    | @moonnaga.VertexIndex
    | @moonnaga.InstanceIndex
    | @moonnaga.Position(_)
    | @moonnaga.PointCoord
    | @moonnaga.SampleIndex
    | @moonnaga.FrontFacing
    | @moonnaga.PrimitiveIndex => true
    _ => false
  }
}

///|
fn analyze_expr_uniformity(
  shader : @moonnaga.Module,
  func : @moonnaga.Function,
) -> Array[Bool] {
  let n = func.expressions.len()
  let nu : Array[Bool] = Array::make(n, false)
  let expr_nu = fn(h : @moonnaga.Handle) -> Bool {
    let i = h.to_int()
    if i >= 0 && i < n {
      nu[i]
    } else {
      false
    }
  }
  for i in 0..<n {
    let h = @moonnaga.Handle::new(i)
    let tainted = match func.expressions.get(h) {
      @moonnaga.Literal(_)
      | @moonnaga.Constant(_)
      | @moonnaga.Override(_)
      | @moonnaga.ZeroValue(_)
      | @moonnaga.ArrayLength(_) => false
      @moonnaga.FunctionArgument(idx) => {
        let ai = idx.to_int()
        if ai >= 0 && ai < func.arguments.length() {
          match func.arguments[ai].binding {
            Some(@moonnaga.BuiltIn(b)) => is_non_uniform_builtin(b)
            Some(@moonnaga.Location(_)) => true
            None => true
          }
        } else {
          false
        }
      }
      @moonnaga.GlobalVariable(gh) =>
        match shader.global_variables.get(gh).space {
          @moonnaga.Uniform | @moonnaga.PushConstant | @moonnaga.Handle => false
          @moonnaga.Storage(_) | @moonnaga.Private | @moonnaga.Function => true
          @moonnaga.WorkGroup => false
        }
      @moonnaga.LocalVariable(_) => true
      @moonnaga.Load(p) => expr_nu(p)
      @moonnaga.Unary(u) => expr_nu(u.expr)
      @moonnaga.Binary(b) => expr_nu(b.left) || expr_nu(b.right)
      @moonnaga.Select(s) =>
        expr_nu(s.condition) || expr_nu(s.accept) || expr_nu(s.reject)
      @moonnaga.Access(a) => expr_nu(a.base) || expr_nu(a.index)
      @moonnaga.AccessIndex(a) => expr_nu(a.base)
      @moonnaga.Splat(s) => expr_nu(s.value)
      @moonnaga.Swizzle(s) => expr_nu(s.vector)
      @moonnaga.As(a) => expr_nu(a.expr)
      @moonnaga.Relational(r) => expr_nu(r.argument)
      @moonnaga.Derivative(d) => expr_nu(d.expr)
      @moonnaga.Compose(c) => {
        let mut any = false
        for comp in c.components {
          if expr_nu(comp) {
            any = true
          }
        }
        any
      }
      @moonnaga.Math(m) => {
        let mut any = expr_nu(m.arg)
        match m.arg1 {
          Some(a) => if expr_nu(a) { any = true }
          None => ()
        }
        match m.arg2 {
          Some(a) => if expr_nu(a) { any = true }
          None => ()
        }
        match m.arg3 {
          Some(a) => if expr_nu(a) { any = true }
          None => ()
        }
        any
      }
      @moonnaga.ImageSample(s) =>
        expr_nu(s.coordinate) ||
        (match s.level {
          @moonnaga.Exact(h) | @moonnaga.Bias(h) => expr_nu(h)
          _ => false
        })
      @moonnaga.ImageLoad(l) => expr_nu(l.coordinate)
      @moonnaga.ImageQuery(_) => false
      @moonnaga.Subgroup(sg) =>
        match sg.op {
          @moonnaga.BroadcastFirst
          | @moonnaga.Broadcast
          | @moonnaga.SubgroupAll
          | @moonnaga.SubgroupAny
          | @moonnaga.Ballot => false
          _ => true
        }
      @moonnaga.CallResult(_) => true
      @moonnaga.AtomicResult(_) => true
      @moonnaga.WorkGroupUniformLoadResult(_) => false
    }
    nu[i] = tainted
  }
  nu
}

///|
fn walk_uniform_stmts(
  fname : String,
  func : @moonnaga.Function,
  nu : Array[Bool],
  stmts : Array[@moonnaga.Statement],
  in_non_uniform : Bool,
  issues : Array[UniformityIssue],
) -> Unit {
  let is_nu = fn(h : @moonnaga.Handle) -> Bool {
    let i = h.to_int()
    if i >= 0 && i < nu.length() {
      nu[i]
    } else {
      false
    }
  }
  for stmt in stmts {
    match stmt {
      @moonnaga.ControlBarrier(kind) =>
        if in_non_uniform {
          let op = match kind {
            @moonnaga.Subgroup => "subgroupBarrier"
            _ => "workgroupBarrier"
          }
          issues.push({
            function_name: fname,
            operation: op,
            reason: "barrier must be executed in uniform control flow",
          })
        }
      @moonnaga.MemoryBarrier(kind) =>
        if in_non_uniform {
          let op = match kind {
            @moonnaga.Storage => "storageBarrier"
            _ => "textureBarrier"
          }
          issues.push({
            function_name: fname,
            operation: op,
            reason: "memory barrier must be executed in uniform control flow",
          })
        }
      @moonnaga.WorkGroupUniformLoad(_) =>
        if in_non_uniform {
          issues.push({
            function_name: fname,
            operation: "workgroupUniformLoad",
            reason: "workgroupUniformLoad must be executed in uniform control flow",
          })
        }
      @moonnaga.Emit(h) =>
        if in_non_uniform {
          match func.expressions.get(h) {
            @moonnaga.Derivative(_) =>
              issues.push({
                function_name: fname,
                operation: "derivative",
                reason: "derivative must be evaluated in uniform control flow",
              })
            @moonnaga.ImageSample(s) =>
              if s.level == @moonnaga.Auto {
                issues.push({
                  function_name: fname,
                  operation: "textureSample",
                  reason: "implicit-LOD textureSample must be called in uniform control flow",
                })
              }
            _ => ()
          }
        }
      @moonnaga.If(b) => {
        let next_nu = in_non_uniform || is_nu(b.condition)
        walk_uniform_stmts(fname, func, nu, b.accept, next_nu, issues)
        walk_uniform_stmts(fname, func, nu, b.reject, next_nu, issues)
      }
      @moonnaga.Switch(sw) => {
        let next_nu = in_non_uniform || is_nu(sw.selector)
        for c in sw.cases {
          walk_uniform_stmts(fname, func, nu, c.body, next_nu, issues)
        }
      }
      @moonnaga.Loop(lp) => {
        let cond_nu = match lp.break_if {
          Some(h) => is_nu(h)
          None => false
        }
        let next_nu = in_non_uniform || cond_nu
        walk_uniform_stmts(fname, func, nu, lp.body, next_nu, issues)
        walk_uniform_stmts(fname, func, nu, lp.continuing, next_nu, issues)
      }
      @moonnaga.Block(inner) =>
        walk_uniform_stmts(fname, func, nu, inner, in_non_uniform, issues)
      _ => ()
    }
  }
}
