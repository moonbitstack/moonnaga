// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Open shader frontend contract. Third-party callers implement `Frontend` and
/// register it on `FrontendRegistry` to parse custom shader DSLs or node graphs
/// directly into `@moonnaga.Module`.
pub(open) trait Frontend {
  ///|
  /// Lowercase frontend identifier (e.g. `"wgsl"`, `"spirv"`).
  fn name(Self) -> String
  ///|
  /// Parse raw UTF-8 source bytes into a `@moonnaga.Module`.
  fn parse(Self, Bytes) -> @moonnaga.Module raise Failed
}

///|
/// Built-in W3C WGSL text frontend.
pub struct WgslFrontend {}

///|
/// Create a `WgslFrontend`.
pub fn WgslFrontend::new() -> WgslFrontend {
  WgslFrontend::{ }
}

///|
/// Frontend identifier `"wgsl"`.
pub impl Frontend for WgslFrontend with fn name(_self) {
  "wgsl"
}

///|
/// Decode UTF-8 WGSL source bytes and lower them to a `@moonnaga.Module`.
pub impl Frontend for WgslFrontend with fn parse(_self, source) {
  let text = @utf8.decode(source[:]) catch {
    _ => fail("WGSL source is not valid UTF-8", @moonnaga.Span::new(0, 0))
  }
  match parse(text) {
    Ok(shader) => shader
    Err(err) => raise Failed(err)
  }
}

///|
/// Mutable registry of shader frontends supporting custom `&Frontend` plugins.
struct FrontendRegistry {
  entries : Array[&Frontend]
}

///|
/// Create an empty frontend registry.
pub fn FrontendRegistry::empty() -> FrontendRegistry {
  { entries: [], }
}

///|
/// Create a registry pre-populated with `"wgsl"`.
pub fn FrontendRegistry::standard() -> FrontendRegistry {
  let reg = FrontendRegistry::empty()
  reg.register(WgslFrontend::new())
  reg
}

///|
/// Register a frontend at highest priority, replacing any existing entry with
/// the same lowercase `name()`.
pub fn FrontendRegistry::register(
  self : FrontendRegistry,
  frontend : &Frontend,
) -> Unit {
  let key = frontend.name().to_lower()
  let filtered : Array[&Frontend] = [frontend]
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
/// Look up a registered frontend by name (case-insensitive).
pub fn FrontendRegistry::find(
  self : FrontendRegistry,
  name : StringView,
) -> &Frontend? {
  let key = name.to_owned().to_lower()
  for frontend in self.entries {
    if frontend.name().to_lower() == key {
      return Some(frontend)
    }
  }
  None
}

///|
/// Parse source bytes with the named frontend.
pub fn FrontendRegistry::parse(
  self : FrontendRegistry,
  name : StringView,
  source : Bytes,
) -> @moonnaga.Module raise Failed {
  match self.find(name) {
    Some(frontend) => frontend.parse(source)
    None => fail("unknown frontend `\{name}`", @moonnaga.Span::new(0, 0))
  }
}
