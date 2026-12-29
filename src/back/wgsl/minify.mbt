// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Formatting mode for WGSL output.
#derive(Eq, Debug)
pub(all) enum WgslMode {
  /// Standard indented, human-readable WGSL.
  Pretty
  /// Single-line whitespace-collapsed WGSL preserving all identifiers.
  Compact
  /// Collapsed WGSL with short local/temporary names (`v0`, `v1`, ...).
  /// Entry point names, override names, and global bindings are preserved.
  Minify
}

///|
/// Write a module as WGSL in the requested formatting mode.
pub fn write_module_with_mode(
  shader : @moonnaga.Module,
  mode : WgslMode,
) -> String {
  let pretty = write_module(shader)
  match mode {
    Pretty => pretty
    Compact => collapse_whitespace(pretty)
    Minify => minify_wgsl(pretty, collect_preserved_names(shader))
  }
}

///|
fn collect_preserved_names(shader : @moonnaga.Module) -> Map[String, Bool] {
  let keep : Map[String, Bool] = Map([])
  for ep in shader.entry_points {
    keep[ep.name] = true
  }
  shader.overrides.each(fn(_, o) { keep[o.name] = true })
  shader.global_variables.each(fn(_, g) {
    match g.name {
      Some(name) => keep[name] = true
      None => ()
    }
  })
  shader.types.each(fn(_, t) {
    match t.name {
      Some(name) => keep[name] = true
      None => ()
    }
  })
  keep
}

///|
fn collapse_whitespace(src : String) -> String {
  let out = StringBuilder()
  let mut pending_space = false
  let mut prev = ' '
  for ch in src {
    if ch == ' ' || ch == '\t' || ch == '\r' || ch == '\n' {
      pending_space = true
    } else {
      let is_punct = is_wgsl_punct(ch) || is_wgsl_punct(prev)
      if pending_space && !out.is_empty() && !is_punct {
        out.write_char(' ')
      }
      out.write_char(ch)
      pending_space = false
      prev = ch
    }
  }
  out.to_string()
}

///|
fn minify_wgsl(src : String, preserve : Map[String, Bool]) -> String {
  let collapsed = collapse_whitespace(src)
  let renames : Map[String, String] = Map([])
  let mut counter = 0
  let tokens = tokenize_wgsl_idents(collapsed)
  // Pass 1: find `let <name>` and `var <name>` local declarations eligible for shortening.
  for i in 0..<tokens.length() {
    if (tokens[i] == "let" || tokens[i] == "var") && i + 1 < tokens.length() {
      let name = tokens[i + 1]
      if is_ident_start(name) &&
        !preserve.contains(name) &&
        !renames.contains(name) &&
        name.length() > 2 &&
        !is_wgsl_keyword(name) {
        renames[name] = "v" + counter.to_string()
        counter += 1
      }
    }
  }
  // Pass 2: rewrite identifiers using the rename map.
  let out = StringBuilder()
  for tok in tokens {
    match renames.get(tok) {
      Some(short) => out.write_string(short)
      None => out.write_string(tok)
    }
  }
  out.to_string()
}

///|
fn tokenize_wgsl_idents(src : String) -> Array[String] {
  let tokens : Array[String] = []
  let chars = src.to_array()
  let mut i = 0
  while i < chars.length() {
    if is_ident_char(chars[i]) {
      let start = i
      while i < chars.length() && is_ident_char(chars[i]) {
        i += 1
      }
      let buf = StringBuilder()
      for j in start..<i {
        buf.write_char(chars[j])
      }
      tokens.push(buf.to_string())
    } else {
      let buf = StringBuilder()
      buf.write_char(chars[i])
      tokens.push(buf.to_string())
      i += 1
    }
  }
  tokens
}

///|
fn is_ident_char(ch : Char) -> Bool {
  (ch >= 'a' && ch <= 'z') ||
  (ch >= 'A' && ch <= 'Z') ||
  (ch >= '0' && ch <= '9') ||
  ch == '_'
}

///|
fn is_ident_start(s : String) -> Bool {
  if s.is_empty() {
    return false
  }
  let ch = s.to_array()[0]
  (ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z') || ch == '_'
}

///|
fn is_wgsl_punct(ch : Char) -> Bool {
  match ch {
    '('
    | ')'
    | '{'
    | '}'
    | '['
    | ']'
    | ','
    | ';'
    | ':'
    | '.'
    | '+'
    | '-'
    | '*'
    | '/'
    | '='
    | '<'
    | '>'
    | '!'
    | '&'
    | '|'
    | '^' => true
    _ => false
  }
}

///|
fn is_wgsl_keyword(name : String) -> Bool {
  match name {
    "fn"
    | "let"
    | "var"
    | "const"
    | "override"
    | "struct"
    | "return"
    | "if"
    | "else"
    | "for"
    | "while"
    | "loop"
    | "break"
    | "continue"
    | "switch"
    | "case"
    | "default"
    | "discard"
    | "true"
    | "false"
    | "f32"
    | "f16"
    | "i32"
    | "u32"
    | "bool" => true
    _ => false
  }
}
