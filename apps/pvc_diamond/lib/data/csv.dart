/// A small CSV reader/writer for the catalogue import (AGENT-014 part 2).
/// No package: RFC 4180 quoting («"» around a cell, «""» inside it), commas,
/// semicolons or line breaks inside quotes, CRLF/LF/CR line ends, a UTF-8
/// BOM, and Arabic text. The separator is the one the header line uses
/// (Excel saves «;» where the system list separator is «;»).
library;

/// One record and the line (1-based, in the file) where it starts.
class CsvRecord {
  const CsvRecord(this.line, this.cells);
  final int line;
  final List<String> cells;

  /// True when every cell is blank (Excel leaves such lines at the end).
  bool get isBlank => cells.every((c) => c.trim().isEmpty);
}

/// Removes a leading UTF-8 byte order mark.
String stripBom(String text) => text.startsWith('﻿') ? text.substring(1) : text;

/// The separator of the first line: the most frequent of `,` `;` and tab
/// outside quotes (`,` on a tie or when none appears).
String detectSeparator(String text) {
  final counts = {',': 0, ';': 0, '\t': 0};
  var quoted = false;
  for (var i = 0; i < text.length; i++) {
    final c = text[i];
    if (c == '"') {
      quoted = !quoted;
    } else if (!quoted && (c == '\n' || c == '\r')) {
      break;
    } else if (!quoted && counts.containsKey(c)) {
      counts[c] = counts[c]! + 1;
    }
  }
  var best = ',';
  for (final e in counts.entries) {
    if (e.value > counts[best]!) best = e.key;
  }
  return best;
}

/// Parses [text] into records. Throws [FormatException] with an Arabic
/// message (and the line) on a quote that never closes or text right after
/// a closing quote.
List<CsvRecord> parseCsv(String text, {String? separator}) {
  final s = stripBom(text);
  final sep = separator ?? detectSeparator(s);
  final records = <CsvRecord>[];
  var cells = <String>[];
  final cell = StringBuffer();
  var line = 1;
  var startLine = 1;
  var i = 0;
  var quoted = false;
  var afterQuote = false; // a quoted cell has closed; only sep/EOL may follow
  var any = false; // anything read on the current record

  void endCell() {
    cells.add(cell.toString());
    cell.clear();
    afterQuote = false;
  }

  void endRecord() {
    endCell();
    records.add(CsvRecord(startLine, cells));
    cells = <String>[];
    any = false;
  }

  while (i < s.length) {
    final c = s[i];
    if (quoted) {
      if (c == '"') {
        if (i + 1 < s.length && s[i + 1] == '"') {
          cell.write('"');
          i += 2;
          continue;
        }
        quoted = false;
        afterQuote = true;
        i++;
        continue;
      }
      if (c == '\r' || c == '\n') {
        // A line break inside a cell is kept as «\n».
        if (c == '\r' && i + 1 < s.length && s[i + 1] == '\n') i++;
        cell.write('\n');
        line++;
        i++;
        continue;
      }
      cell.write(c);
      i++;
      continue;
    }
    if (c == sep) {
      endCell();
      any = true;
      i++;
      continue;
    }
    if (c == '\r' || c == '\n') {
      if (c == '\r' && i + 1 < s.length && s[i + 1] == '\n') i++;
      endRecord();
      line++;
      startLine = line;
      i++;
      continue;
    }
    if (afterQuote) {
      if (c == ' ' || c == '\t') {
        i++;
        continue;
      }
      throw FormatException('السطر $line: نص بعد علامة التنصيص المغلقة.');
    }
    if (c == '"' && cell.toString().trim().isEmpty) {
      cell.clear();
      quoted = true;
      any = true;
      i++;
      continue;
    }
    cell.write(c);
    any = true;
    i++;
  }
  if (quoted) {
    throw FormatException(
      'السطر $startLine: علامة تنصيص (") لم تُغلق حتى نهاية الملف.',
    );
  }
  if (any || cell.isNotEmpty || cells.isNotEmpty) endRecord();
  return records;
}

/// One cell for a CSV file: quoted when it holds the separator, a quote,
/// a line break or surrounding spaces.
String csvCell(String value, {String separator = ','}) {
  final needs =
      value.contains(separator) ||
      value.contains('"') ||
      value.contains('\n') ||
      value.contains('\r') ||
      value != value.trim();
  return needs ? '"${value.replaceAll('"', '""')}"' : value;
}

/// A CSV file with a UTF-8 BOM (so Excel shows Arabic correctly) and CRLF
/// line ends (what Excel writes).
String writeCsv(List<List<String>> rows) =>
    '﻿${rows.map((r) => r.map(csvCell).join(',')).join('\r\n')}\r\n';
