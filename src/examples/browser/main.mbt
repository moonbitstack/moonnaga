///|
fn hex_byte(b : Byte) -> String {
  let digits = "0123456789abcdef"
  let v = b.to_int() & 0xff
  let hi = digits[(v >> 4) & 0xf].to_char().unwrap_or('0')
  let lo = digits[v & 0xf].to_char().unwrap_or('0')
  let buf = StringBuilder()
  buf.write_char(hi)
  buf.write_char(lo)
  buf.to_string()
}

///|
fn format_spirv_words(bytes : Array[Byte]) -> (String, Int32) {
  let word_count = bytes.length() / 4
  let limit = if word_count < 64 { word_count } else { 64 }
  let buf = StringBuilder()
  let mut i = 0
  while i < limit {
    if i > 0 {
      if i % 4 == 0 {
        buf.write_char('\n')
      } else {
        buf.write_string("  ")
      }
    }
    if i % 4 == 0 {
      let addr = i * 4
      buf.write_string("0x")
      buf.write_string(hex_byte(((addr >> 8) & 0xff).to_byte()))
      buf.write_string(hex_byte((addr & 0xff).to_byte()))
      buf.write_string(": ")
    }
    let b0 = bytes[i * 4]
    let b1 = bytes[i * 4 + 1]
    let b2 = bytes[i * 4 + 2]
    let b3 = bytes[i * 4 + 3]
    buf.write_string("0x")
    buf.write_string(hex_byte(b3))
    buf.write_string(hex_byte(b2))
    buf.write_string(hex_byte(b1))
    buf.write_string(hex_byte(b0))
    i = i + 1
  }
  if word_count > limit {
    buf.write_string("\n… (+\{word_count - limit} words)")
  }
  (buf.to_string(), word_count)
}

///|
#export_name("compile_shader")
pub fn compile_shader(source : String) -> String {
  let parsed = @compile.parse(source)
  match parsed {
    Err(err) => {
      let j : Json = {
        "ok": Json::boolean(false),
        "stage": Json::string("front/wgsl"),
        "error": Json::string(
          "Line \{err.line}, Col \{err.column}: \{err.message}",
        ),
      }
      j.stringify()
    }
    Ok(shader) => {
      let canonical = @compile.write_wgsl(shader)
      match @compile.validate(shader) {
        Err(verr) => {
          let j : Json = {
            "ok": Json::boolean(false),
            "stage": Json::string("valid"),
            "wgsl": Json::string(canonical),
            "error": Json::string("\{verr.subject}: \{verr.message}"),
          }
          j.stringify()
        }
        Ok(info) => {
          let spv = @compile.write_spirv(shader, info) catch {
            _ => {
              let j : Json = {
                "ok": Json::boolean(false),
                "stage": Json::string("back/spv"),
                "wgsl": Json::string(canonical),
                "error": Json::string("SPIR-V backend refused construct"),
              }
              return j.stringify()
            }
          }
          let (dump, words) = format_spirv_words(spv)
          let j : Json = {
            "ok": Json::boolean(true),
            "stage": Json::string("back/spv · SPIR-V 1.3"),
            "wgsl": Json::string(canonical),
            "spirvDump": Json::string(dump),
            "byteLen": Json::number(spv.length().to_double()),
            "wordLen": Json::number(words.to_double()),
          }
          j.stringify()
        }
      }
    }
  }
}
