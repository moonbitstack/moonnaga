// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Open IR optimization and safety-rewriting pass contract.
/// External packages implement `IrPass` and register it on `PassPipeline`.
pub(open) trait IrPass {
  ///|
  /// Human-readable pass identifier (e.g. `"bounds"`, `"dce"`, `"legalize"`).
  fn name(Self) -> String
  ///|
  /// Transform `shader` in place or return a rewritten module.
  fn run(Self, @moonnaga.Module) -> @moonnaga.Module
}

///|
/// Ordered sequence of `&IrPass` transformations applied to a module.
struct PassPipeline {
  passes : Array[&IrPass]
}

///|
/// Create an empty pass pipeline.
pub fn PassPipeline::new() -> PassPipeline {
  { passes: [], }
}

///|
/// Append a pass to the pipeline and return `self` for chaining.
pub fn PassPipeline::add(self : PassPipeline, pass : &IrPass) -> PassPipeline {
  self.passes.push(pass)
  self
}

///|
/// Return the names of all passes in execution order.
pub fn PassPipeline::names(self : PassPipeline) -> Array[String] {
  self.passes.map(p => p.name())
}

///|
/// Run every pass in order, feeding each output into the next.
pub fn PassPipeline::run(
  self : PassPipeline,
  shader : @moonnaga.Module,
) -> @moonnaga.Module {
  let mut current = shader
  for pass in self.passes {
    current = pass.run(current)
  }
  current
}
