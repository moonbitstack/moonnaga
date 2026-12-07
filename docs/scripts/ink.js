/* Colour for the code a reader is meant to copy. The text is never changed: only spans are
   wrapped around it, so copying a block still yields the exact source. */

(() => {
  const KEYWORDS = new Set([
    // MoonBit
    "fn", "let", "mut", "match", "test", "struct", "enum", "trait", "impl", "pub", "priv",
    "if", "else", "while", "for", "in", "return", "break", "continue", "async", "raise", "catch",
    "guard", "derive", "typealias", "type", "const", "extern", "using", "with", "true", "false",
    "abort", "try", "defer", "errdefer", "as", "is", "not", "loop", "where", "import", "pkgtype",
    "options", "init", "main", "self",
    // WGSL
    "var", "override", "enable", "requires", "alias", "continuing", "switch", "case", "default",
    "discard", "workgroup", "uniform", "storage", "read", "write", "read_write",
  ]);

  const RULES = [
    ["tok-comment", /\/\/[^\n]*/y],
    ["tok-string", /"(?:[^"\\\n]|\\.)*"/y],
    ["tok-attr", /@[A-Za-z_][\w]*/y],
    ["tok-number", /(?:0x[0-9a-fA-F]+|\d+(?:\.\d+)?(?:[eE][+-]?\d+)?[fhiu]?)/y],
    ["tok-ident", /[A-Za-z_][\w]*/y],
  ];

  function paint(text) {
    const out = [];
    let plain = "";
    let index = 0;

    const flush = () => {
      if (plain) {
        out.push(["", plain]);
        plain = "";
      }
    };

    while (index < text.length) {
      let matched = false;
      for (const [kind, pattern] of RULES) {
        pattern.lastIndex = index;
        const match = pattern.exec(text);
        if (!match) continue;
        flush();
        let cls = kind;
        if (kind === "tok-ident") {
          if (KEYWORDS.has(match[0])) cls = "tok-keyword";
          else if (/^[A-Z]/.test(match[0])) cls = "tok-type";
          else cls = "";
        }
        out.push([cls, match[0]]);
        index = pattern.lastIndex;
        matched = true;
        break;
      }
      if (!matched) {
        plain += text[index];
        index += 1;
      }
    }
    flush();
    return out;
  }

  function decorate(block) {
    const source = block.textContent;
    if (!source || source.length > 20000) return;
    const fragment = document.createDocumentFragment();
    for (const [kind, text] of paint(source)) {
      if (kind) {
        const span = document.createElement("span");
        span.className = kind;
        span.textContent = text;
        fragment.appendChild(span);
      } else {
        fragment.appendChild(document.createTextNode(text));
      }
    }
    block.replaceChildren(fragment);
    block.dataset.inked = "true";
  }

  const ready = () => {
    document.querySelectorAll('pre[data-lang="mbt"], pre[data-lang="moonbit"], pre[data-lang="wgsl"]').forEach((block) => {
      if (!block.dataset.inked) decorate(block);
    });
  };

  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", ready);
  } else {
    ready();
  }
})();
