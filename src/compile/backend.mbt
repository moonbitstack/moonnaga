// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Error raised when a shader backend cannot emit a module.
#derive(Eq, Debug)
pub(all) suberror BackendError {
  /// Backend emission failed with diagnostic `reason`.
  Failed(String)
}

///|
/// Open shader target backend contract. Third-party callers implement `Backend`
/// and register it on `BackendRegistry` to add custom targets (e.g. PTX/CUDA,
/// Air, DXIL) or override built-in backends.
pub(open) trait Backend {
  ///|
  /// Lowercase backend identifier (e.g. `"wgsl"`, `"spirv"`, `"msl"`, `"hlsl"`, `"glsl"`).
  fn name(Self) -> String
  ///|
  /// Emit target bytes (UTF-8 text or binary words) from a validated module.
  fn emit(Self, @moonnaga.Module, @valid.ModuleInfo) -> Bytes raise BackendError
}

///|
/// Built-in WGSL text backend.
pub struct WgslBackend {}

///|
/// Create a `WgslBackend`.
pub fn WgslBackend::new() -> WgslBackend {
  WgslBackend::{ }
}

///|
/// Backend identifier `"wgsl"`.
pub impl Backend for WgslBackend with fn name(_self) {
  "wgsl"
}

///|
/// Emit UTF-8 WGSL source bytes.
pub impl Backend for WgslBackend with fn emit(_self, shader, _info) {
  @utf8.encode(@text.write_module(shader))
}

///|
/// Built-in SPIR-V binary backend.
pub struct SpvBackend {}

///|
/// Create a `SpvBackend`.
pub fn SpvBackend::new() -> SpvBackend {
  SpvBackend::{ }
}

///|
/// Backend identifier `"spirv"`.
pub impl Backend for SpvBackend with fn name(_self) {
  "spirv"
}

///|
/// Emit SPIR-V binary bytes.
pub impl Backend for SpvBackend with fn emit(_self, shader, info) {
  let bytes = @spv.write_module(shader, info) catch {
    @spv.Unsupported(u) => raise BackendError::Failed(u.feature)
  }
  Bytes::from_array(bytes)
}

///|
/// Built-in Metal Shading Language backend.
pub struct MslBackend {}

///|
/// Create an `MslBackend`.
pub fn MslBackend::new() -> MslBackend {
  MslBackend::{ }
}

///|
/// Backend identifier `"msl"`.
pub impl Backend for MslBackend with fn name(_self) {
  "msl"
}

///|
/// Emit UTF-8 MSL source bytes.
pub impl Backend for MslBackend with fn emit(_self, shader, info) {
  @utf8.encode(@msl.write_module(shader, info))
}

///|
/// Built-in HLSL SM 6.0+ backend.
pub struct HlslBackend {}

///|
/// Create an `HlslBackend`.
pub fn HlslBackend::new() -> HlslBackend {
  HlslBackend::{ }
}

///|
/// Backend identifier `"hlsl"`.
pub impl Backend for HlslBackend with fn name(_self) {
  "hlsl"
}

///|
/// Emit UTF-8 HLSL source bytes.
pub impl Backend for HlslBackend with fn emit(_self, shader, info) {
  @utf8.encode(@hlsl.write_module(shader, info))
}

///|
/// Built-in Vulkan GLSL 450 backend.
pub struct GlslBackend {}

///|
/// Create a `GlslBackend`.
pub fn GlslBackend::new() -> GlslBackend {
  GlslBackend::{ }
}

///|
/// Backend identifier `"glsl"`.
pub impl Backend for GlslBackend with fn name(_self) {
  "glsl"
}

///|
/// Emit UTF-8 GLSL source bytes.
pub impl Backend for GlslBackend with fn emit(_self, shader, info) {
  @utf8.encode(@glsl.write_module(shader, info))
}

///|
/// Mutable registry of shader backends supporting priority override and custom
/// third-party `&Backend` registration.
pub struct BackendRegistry {
  priv entries : Array[&Backend]
}

///|
/// Create an empty backend registry.
pub fn BackendRegistry::empty() -> BackendRegistry {
  { entries: [], }
}

///|
/// Create a registry pre-populated with `"wgsl"`, `"spirv"`, `"msl"`, `"hlsl"`, and `"glsl"`.
pub fn BackendRegistry::standard() -> BackendRegistry {
  let reg = BackendRegistry::empty()
  reg.register(GlslBackend::new())
  reg.register(HlslBackend::new())
  reg.register(MslBackend::new())
  reg.register(SpvBackend::new())
  reg.register(WgslBackend::new())
  reg
}

///|
/// Register a backend at highest priority, replacing any existing entry with
/// the same lowercase `name()`.
pub fn BackendRegistry::register(
  self : BackendRegistry,
  backend : &Backend,
) -> Unit {
  let key = backend.name().to_lower()
  let filtered : Array[&Backend] = [backend]
  for existing in self.entries {
    if existing.name().to_lower() != key {
      filtered.push(existing)
    }
  }
  self.entries.clear()
  for entry in filtered {
    self.entries.push(entry)
  }
}

///|
/// Look up a registered backend by name (case-insensitive).
pub fn BackendRegistry::find(
  self : BackendRegistry,
  name : StringView,
) -> &Backend? {
  let key = name.to_owned().to_lower()
  for backend in self.entries {
    if backend.name().to_lower() == key {
      return Some(backend)
    }
  }
  None
}

///|
/// Return the names of all registered backends in priority order.
pub fn BackendRegistry::names(self : BackendRegistry) -> Array[String] {
  self.entries.map(b => b.name())
}

///|
/// Emit target bytes for `shader` using the named backend.
pub fn BackendRegistry::compile(
  self : BackendRegistry,
  name : StringView,
  shader : @moonnaga.Module,
  info : @valid.ModuleInfo,
) -> Bytes raise BackendError {
  match self.find(name) {
    Some(backend) => backend.emit(shader, info)
    None => raise BackendError::Failed("unknown backend \{name}")
  }
}

///|
/// Emit UTF-8 text for `shader` using the named text backend.
pub fn BackendRegistry::compile_text(
  self : BackendRegistry,
  name : StringView,
  shader : @moonnaga.Module,
  info : @valid.ModuleInfo,
) -> String raise BackendError {
  let bytes = self.compile(name, shader, info)
  @utf8.decode(bytes[:]) catch {
    _ => raise BackendError::Failed("backend \{name} did not emit valid UTF-8")
  }
}
