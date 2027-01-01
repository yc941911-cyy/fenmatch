///|
/// Convert a signed, fixed-point decimal amount to integer fen.
/// Reject scientific notation, separators and any rounding. The digit limit
/// also bounds the largest sum possible under the per-file record limit.
pub fn parse_fen(input : String) -> Int64? {
  let value = input.trim().to_owned()
  if value.is_empty() || value.length() > 14 {
    return None
  }
  let mut negative = false
  let mut digits = 0
  let mut fraction = -1
  let mut total = 0L
  for index, c in value {
    if index == 0 && (c == '-' || c == '+') {
      negative = c == '-'
    } else if c == '.' && digits > 0 && fraction == -1 {
      fraction = 0
    } else if c >= '0' && c <= '9' {
      if fraction == -1 {
        digits += 1
        if digits > 10 {
          return None
        }
      } else {
        fraction += 1
        if fraction > 2 {
          return None
        }
      }
      total = total * 10L + (c.to_int() - 48).to_int64()
    } else {
      return None
    }
  }
  if digits == 0 || fraction == 0 {
    return None
  }
  let fen = match fraction {
    -1 => total * 100L
    1 => total * 10L
    _ => total
  }
  Some(if negative { -fen } else { fen })
}

///|
/// Format every Int64, including its minimum, without negating the full value.
pub fn format_fen(fen : Int64) -> String {
  let units = fen / 100L
  let remainder = fen % 100L
  let sign = if fen < 0L { "-" } else { "" }
  let main = if units < 0L { -units } else { units }
  let cents = if remainder < 0L { -remainder } else { remainder }
  let pad = if cents < 10L { "0" } else { "" }
  "\{sign}\{main}.\{pad}\{cents}"
}
