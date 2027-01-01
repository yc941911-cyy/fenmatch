///|
/// File-level failures stop the comparison. Row-level failures become findings.
#derive(Eq)
pub(all) suberror InputError {
  InputError(String)
}

///|
/// A logical record can occupy several lines. Keep its first physical line.
#derive(ToJson)
pub struct Row {
  line : Int32
  cells : Array[String]
}

///|
pub struct Sheet {
  headers : Array[String]
  rows : Array[Row]
  delimiter : String
}

///|
priv enum Phase {
  Start
  Plain
  Quoted
  Closed
}

///|
/// Count only separators outside quotes in the first non-blank record.
/// Ambiguity is a mapping error, never a reason to guess the wrong columns.
fn detect_delimiter(input : String) -> Char raise InputError {
  let mut quoted = false
  let mut comma = 0
  let mut tabs = 0
  let mut semi = 0
  let mut started = false
  for i, c in input {
    if i == 0 && c == '\u{feff}' {
      continue
    }
    if c == '"' {
      quoted = !quoted
    }
    if !quoted {
      match c {
        ',' => comma += 1
        '\t' => tabs += 1
        ';' => semi += 1
        '\n' | '\r' => if started { break } else { continue }
        _ => ()
      }
    }
    started = true
  }
  if comma > tabs && comma > semi {
    ','
  } else if tabs > comma && tabs > semi {
    '\t'
  } else if semi > comma && semi > tabs {
    ';'
  } else {
    raise InputError(
      "无法判定分隔符，请检查首行表头，或手动指定逗号、分号或制表符。",
    )
  }
}

///|
fn push_field(
  fields : Array[String],
  buf : StringBuilder,
  row : Int32,
) -> Unit raise InputError {
  if fields.length() >= 128 {
    raise InputError("第 \{row} 行超过 128 列。")
  }
  fields.push(buf.to_string())
  buf.reset()
}

///|
/// Parse comma, tab or semicolon exports. Empty physical lines are ignored.
/// CRLF is counted once, including inside quoted fields.
pub fn parse_sheet(
  input : String,
  delimiter~ : String = "auto",
) -> Sheet raise InputError {
  if input.length() > 8388608 {
    raise InputError(
      "单表超过 8,388,608 个 UTF-16 码元，请按订单号分批核对。",
    )
  }
  let sep = match delimiter {
    "auto" => detect_delimiter(input)
    "," => ','
    ";" => ';'
    "\t" => '\t'
    _ => raise InputError("仅支持逗号、分号和制表符。")
  }
  let rows : Array[Row] = []
  let mut fields : Array[String] = []
  let mut line = 1
  let mut start = 1
  let mut prev_cr = false
  let field = StringBuilder()
  let mut state = Start
  let mut size = 0
  for i, c in input {
    if i == 0 && c == '\u{feff}' {
      continue
    }
    if c == '\u{0000}' {
      raise InputError(
        "第 \{line} 行含空字符。请将源文件另存为 UTF-8 CSV。",
      )
    }
    let skip = prev_cr && c == '\n'
    prev_cr = c == '\r'
    if skip {
      continue
    }
    size += 1
    if size > 262144 {
      raise InputError("第 \{start} 行的单条记录过长。")
    }
    if c == '\r' || c == '\n' {
      if state is Quoted {
        field.write_char('\n')
      } else {
        if !(state is Start && fields.is_empty()) {
          push_field(fields, field, start)
          rows.push({ line: start, cells: fields, })
          if rows.length() > 50001 {
            raise InputError(
              "单表上限为 50,000 条记录，请按订单号分批核对。",
            )
          }
        }
        fields = []
        state = Start
        start = line + 1
        size = 0
      }
      line += 1
    } else if c == sep && !(state is Quoted) {
      push_field(fields, field, start)
      state = Start
    } else if c == '"' {
      state = match state {
        Start => Quoted
        Plain =>
          raise InputError(
            "第 \{line} 行的引号位置错误，请将整个字段用双引号包围。",
          )
        Quoted => Closed
        Closed => {
          field.write_char('"')
          Quoted
        }
      }
    } else {
      match state {
        Start => state = Plain
        Closed =>
          raise InputError(
            "第 \{line} 行的结束引号后还有其他字符。",
          )
        _ => ()
      }
      field.write_char(c)
    }
  }
  if state is Quoted {
    raise InputError("第 \{start} 行开始的引号没有闭合。")
  }
  if !(state is Start && fields.is_empty()) {
    push_field(fields, field, start)
    rows.push({ line: start, cells: fields, })
  }
  if rows.length() == 0 {
    raise InputError("找不到表头。")
  }
  if rows.length() > 50001 {
    raise InputError(
      "单表上限为 50,000 条记录，请按订单号分批核对。",
    )
  }
  let headers = rows[0].cells.map(s => s.trim().to_owned())
  if headers.length() < 2 {
    raise InputError("每张表至少要有单号和金额两列。")
  }
  let names : Map[String, Bool] = Map([])
  for i, h in headers {
    if h.is_empty() {
      raise InputError("第 \{i+1} 列表头为空。")
    }
    let key = h.to_lower()
    if names.contains(key) {
      raise InputError(
        "表头「\{h}」重复，请给每一列取不同的名字。",
      )
    }
    names[key] = true
  }
  let data = rows[1:].to_owned()
  for row in data {
    if row.cells.length() != headers.length() {
      raise InputError(
        "第 \{row.line} 行有 \{row.cells.length()} 列，表头有 \{headers.length()} 列。请检查分隔符和引号。",
      )
    }
  }
  { headers, rows: data, delimiter: sep.to_string(), }
}
