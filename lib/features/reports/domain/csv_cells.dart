/// Text marker plus retained tab: protects spreadsheet input even when an
/// importer removes the apostrophe. Ordinary text is preserved exactly.
String sanitizeCsvCell(String value) {
  if (value.isEmpty) return value;
  final candidate = value.replaceFirst(
    RegExp(
      r'^[\u0000-\u0020\u007f-\u00a0\u1680\u180e\u2000-\u200f\u2028-\u202f\u205f-\u206f\u3000\ufeff]+',
    ),
    '',
  );
  if (value.startsWith('\t')) return "'\t$value";
  if (value.startsWith('\r')) return "'\t$value";
  if (value.startsWith('\n')) return "'\t$value";
  if (candidate.isEmpty) return value;
  switch (candidate[0]) {
    case '=':
    case '+':
    case '-':
    case '@':
    case '＝':
    case '＋':
    case '－':
    case '＠':
      return "'\t$value";
    default:
      return value;
  }
}

String escapeCsvValue(String value, {bool alwaysQuote = false}) {
  var needsQuotes = alwaysQuote;
  if (!needsQuotes) {
    needsQuotes = requiresCsvQuotes(value);
  }
  if (!needsQuotes) {
    return value;
  }
  final escapedValue = value.replaceAll('"', '""');
  return '"$escapedValue"';
}

/// The same quoting rules as the previous csv encoder, plus the existing text
/// safety marker. Keep space handling: leading/trailing ASCII spaces are quoted.
bool requiresCsvQuotes(String value) {
  if (value.startsWith("'\t")) return true;
  if (value.contains(',')) return true;
  if (value.contains('\n')) return true;
  if (value.contains('\r')) return true;
  if (value.contains('"')) return true;
  if (value.startsWith(' ')) return true;
  if (value.endsWith(' ')) return true;
  return false;
}
