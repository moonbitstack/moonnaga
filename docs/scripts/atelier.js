/* The atelier: the archive's own compiler, built to JavaScript, running in the two arches. */

const PRESETS = {
  compute: `@group(0) @binding(0) var<storage, read_write> data: array<f32>;

@compute @workgroup_size(64)
fn scale(@builtin(global_invocation_id) id: vec3<u32>) {
  let i = id.x;
  data[i] = data[i] * 2.0 + 1.0;
}`,
  vertex: `struct ArchOut {
  @builtin(position) clip: vec4<f32>,
  @location(0) uv: vec2<f32>,
}

@vertex
fn arch_vs(@builtin(vertex_index) idx: u32) -> ArchOut {
  let x = f32(i32(idx) - 1);
  let y = f32(i32(idx & 1u) * 2 - 1);
  var out: ArchOut;
  out.clip = vec4<f32>(x, y, 0.0, 1.0);
  out.uv = vec2<f32>(x * 0.5 + 0.5, y * 0.5 + 0.5);
  return out;
}`,
  fragment: `@fragment
fn gouache_fs(@location(0) uv: vec2<f32>) -> @location(0) vec4<f32> {
  let shade = vec3<f32>(0.05, 0.23, 0.56);
  let light = vec3<f32>(0.96, 0.64, 0.07);
  let mixed = shade * (1.0 - uv.x) + light * uv.x;
  return vec4<f32>(mixed, 1.0);
}`,
  refusal: `@compute @workgroup_size(8)
fn lit() {
  let overexposed: u32 = 3.14159;
}`,
};

const editor = document.getElementById("wgsl-editor");
const readout = document.getElementById("spirv-readout");
const badge = document.getElementById("pass-badge");
const counter = document.getElementById("word-count");

function write(lines) {
  const fragment = document.createDocumentFragment();
  for (const line of lines) {
    const [text, kind] = Array.isArray(line) ? line : [line, null];
    if (kind) {
      const span = document.createElement("span");
      span.className = kind;
      span.textContent = text;
      fragment.appendChild(span);
    } else {
      fragment.appendChild(document.createTextNode(text));
    }
    fragment.appendChild(document.createTextNode("\n"));
  }
  readout.replaceChildren(fragment);
}

function dumpLines(dump) {
  return dump.split("\n").map((line) => {
    const match = /^(0x[0-9a-f]{4}:)(\s.*)$/.exec(line);
    return match ? [[match[1], "rid-addr"], [match[2], "rid-word"]] : line;
  }).flat();
}

function render(result) {
  if (!result.ok) {
    botch(result);
    return;
  }
  readout.classList.remove("is-refused");
  badge.textContent = result.stage;
  counter.textContent = `${result.wordLen} words · ${result.byteLen} B`;
  write([
    [`; SPIR-V 1.3 · ${result.wordLen} words · ${result.byteLen} bytes`, "rid-note"],
    "",
    ...dumpLines(result.spirvDump),
    "",
    ["; the module, written back as WGSL", "rid-note"],
    ...result.wgsl.split("\n").map((line) => [line, "rid-wgsl"]),
  ]);
}

function botch(result) {
  readout.classList.add("is-refused");
  badge.textContent = result.stage;
  counter.textContent = "refused";
  const lines = [
    [`; refused in ${result.stage}`, "rid-note"],
    "",
    [result.error, "rid-error"],
  ];
  if (result.wgsl) {
    lines.push("", ["; parsed, but not valid", "rid-note"], ...result.wgsl.split("\n").map((line) => [line, "rid-wgsl"]));
  }
  write(lines);
}

function quiet(message) {
  readout.classList.remove("is-refused");
  write([[`; ${message}`, "rid-note"]]);
}

if (editor && readout) {
  let compile = null;

  const run = () => {
    if (!compile) return;
    let parsed;
    try {
      parsed = JSON.parse(compile(editor.value));
    } catch (error) {
      quiet(`the engine could not be read: ${error.message}`);
      return;
    }
    render(parsed);
  };

  editor.value = PRESETS.compute;

  try {
    const engine = await import("../engine/moonnaga.js");
    compile = engine.compile_shader;
    run();
  } catch (_) {
    quiet("docs/engine/moonnaga.js is built by the Docs workflow; run moon build --target js --release src/examples/browser to compile in the browser.");
  }

  let timer = 0;
  editor.addEventListener("input", () => {
    window.clearTimeout(timer);
    timer = window.setTimeout(run, 120);
  });

  document.querySelectorAll("[data-preset]").forEach((button) => {
    button.addEventListener("click", () => {
      document.querySelectorAll("[data-preset]").forEach((other) => other.classList.remove("is-on"));
      button.classList.add("is-on");
      editor.value = PRESETS[button.dataset.preset] || PRESETS.compute;
      run();
    });
  });
}
