// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// The parser's whole state: the token stream, the position in it, and the one
/// piece of lookahead the grammar needs.
pub(all) struct Parser {
  tokens : Array[Token]
  mut pos : Int32
  mut pending_greater : Bool
  mut in_template : Bool
}

///|
pub fn Parser::new(tokens : Array[Token]) -> Parser {
  { tokens, pos: 0, pending_greater: false, in_template: false, }
}

///|
fn Parser::peek(self : Parser) -> Token {
  self.tokens[self.pos.to_int()]
}

///|
fn Parser::peek_kind(self : Parser) -> TokenKind {
  if self.pending_greater {
    Punct(Greater)
  } else {
    self.peek().kind
  }
}

///|
fn Parser::peek_span(self : Parser) -> @moonnaga.Span {
  self.peek().span
}

///|
fn Parser::advance(self : Parser) -> Token {
  let token = self.tokens[self.pos.to_int()]
  if self.pos.to_int() + 1 < self.tokens.length() {
    self.pos = self.pos + 1
  }
  token
}

///|
fn Parser::at_punct(self : Parser, punct : Punct) -> Bool {
  match self.peek_kind() {
    Punct(seen) => seen == punct
    _ => false
  }
}

///|
fn Parser::eat_punct(self : Parser, punct : Punct) -> Bool {
  if self.at_punct(punct) {
    if self.pending_greater {
      self.pending_greater = false
    } else {
      ignore(self.advance())
    }
    true
  } else {
    false
  }
}

///|
fn Parser::expect_punct(
  self : Parser,
  punct : Punct,
) -> @moonnaga.Span raise Failed {
  let span = self.peek_span()
  if self.eat_punct(punct) {
    span
  } else {
    fail("expected \{punct_name(punct)}", span)
  }
}

///|
fn Parser::expect_greater(self : Parser) -> Unit raise Failed {
  if self.pending_greater {
    self.pending_greater = false
    return
  }
  match self.peek_kind() {
    Punct(Greater) => ignore(self.advance())
    Punct(ShiftRight) => {
      ignore(self.advance())
      self.pending_greater = true
    }
    _ => fail("expected `>`", self.peek_span())
  }
}

///|
fn Parser::at_word(self : Parser, word : String) -> Bool {
  match self.peek_kind() {
    Ident(name) => name == word
    _ => false
  }
}

///|
fn Parser::eat_word(self : Parser, word : String) -> Bool {
  if self.at_word(word) {
    ignore(self.advance())
    true
  } else {
    false
  }
}

///|
fn Parser::expect_ident(self : Parser) -> (String, @moonnaga.Span) raise Failed {
  let token = self.peek()
  match token.kind {
    Ident(name) => {
      ignore(self.advance())
      (name, token.span)
    }
    _ => fail("expected a name", token.span)
  }
}

///|
fn Parser::expect_word(self : Parser, word : String) -> Unit raise Failed {
  if !self.eat_word(word) {
    fail("expected `\{word}`", self.peek_span())
  }
}

///|
fn Parser::at_eof(self : Parser) -> Bool {
  match self.peek_kind() {
    Eof => true
    _ => false
  }
}

///|
fn punct_name(punct : Punct) -> String {
  match punct {
    Arrow => "->"
    Comma => ","
    Dot => "."
    Semicolon => ";"
    Colon => ":"
    ParenLeft => "("
    ParenRight => ")"
    BracketLeft => "["
    BracketRight => "]"
    BraceLeft => "{"
    BraceRight => "}"
    At => "@"
    Plus => "+"
    Minus => "-"
    Star => "*"
    Slash => "/"
    Percent => "%"
    And => "&"
    Or => "|"
    Xor => "^"
    Not => "!"
    Tilde => "~"
    ShiftLeft => "<<"
    ShiftRight => ">>"
    Equal => "="
    EqualEqual => "=="
    NotEqual => "!="
    Less => "<"
    LessEqual => "<="
    Greater => ">"
    GreaterEqual => ">="
    LogicalAnd => "&&"
    LogicalOr => "||"
    PlusEqual => "+="
    MinusEqual => "-="
    StarEqual => "*="
    SlashEqual => "/="
    PercentEqual => "%="
    AndEqual => "&="
    OrEqual => "|="
    XorEqual => "^="
    ShiftLeftEqual => "<<="
    ShiftRightEqual => ">>="
    Increment => "++"
    Decrement => "--"
  }
}
