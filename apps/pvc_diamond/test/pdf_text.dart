import 'dart:convert';
import 'dart:io';

/// Reads the text of the PDFs this app writes with `package:pdf`: plain
/// objects, one Flate-compressed content stream and Type0 fonts with a
/// ToUnicode CMap. Test-only: it reports what a reader copies out, it is not
/// a general PDF parser.
String pdfText(List<int> bytes) {
  final source = latin1.decode(bytes);
  final dicts = <int, String>{};
  final streams = <int, String>{};
  for (final match in RegExp(r'(\d+) 0 obj\b').allMatches(source)) {
    final number = int.parse(match[1]!);
    final end = source.indexOf('endobj', match.end);
    if (end < 0) continue;
    final body = source.substring(match.end, end);
    final streamAt = body.indexOf('stream');
    if (streamAt < 0) {
      dicts[number] = body;
      continue;
    }
    dicts[number] = body.substring(0, streamAt);
    var start = match.end + streamAt + 'stream'.length;
    if (source.startsWith('\r\n', start)) {
      start += 2;
    } else if (start < source.length &&
        (source[start] == '\r' || source[start] == '\n')) {
      start += 1;
    }
    final stop = source.indexOf('endstream', start);
    if (stop < 0) continue;
    final raw = source.substring(start, stop);
    try {
      streams[number] = dicts[number]!.contains('/FlateDecode')
          ? latin1.decode(zlib.decode(latin1.encode(raw)))
          : raw;
    } on Object {
      // Embedded font programs are binary; only text streams are read.
    }
  }

  // dart_pdf writes compact dictionaries: /Type/Page/Resources<<...
  final isPage = RegExp(r'/Type\s*/Page\b');
  final isPages = RegExp(r'/Type\s*/Pages');
  String? page;
  for (final dict in dicts.values) {
    if (isPage.hasMatch(dict) &&
        !isPages.hasMatch(dict) &&
        RegExp(r'/Contents\s+\d+\s+0\s+R').hasMatch(dict)) {
      page = dict;
      break;
    }
  }
  if (page == null) return '';

  final maps = <String, Map<int, String>>{};
  final fontSection =
      RegExp(r'/Font\s*<<([\s\S]*?)>>').firstMatch(page)?[1] ?? '';
  for (final match in RegExp(
    r'/(F\d+)\s+(\d+)\s+0\s+R',
  ).allMatches(fontSection)) {
    final font = dicts[int.parse(match[2]!)] ?? '';
    final reference = RegExp(r'/ToUnicode\s+(\d+)\s+0\s+R').firstMatch(font);
    if (reference == null) continue;
    maps[match[1]!] = _cmap(streams[int.parse(reference[1]!)] ?? '');
  }

  final contents = RegExp(r'/Contents\s+(\d+)\s+0\s+R').firstMatch(page);
  if (contents == null) return '';
  final text = streams[int.parse(contents[1]!)] ?? '';
  final out = StringBuffer();
  var font = '';
  for (final match in RegExp(
    r'/(F\d+)\s+[-\d.]+\s+Tf|\[([^\]]*)\]\s*TJ|<([0-9A-Fa-f]*)>\s*Tj',
  ).allMatches(text)) {
    if (match[1] != null) {
      font = match[1]!;
      continue;
    }
    final map = maps[font];
    if (map == null) continue;
    final line = StringBuffer();
    for (final hex in RegExp(
      r'<([0-9A-Fa-f]*)>',
    ).allMatches(match[2] ?? match[3] ?? '')) {
      final code = hex[1]!;
      for (var i = 0; i + 4 <= code.length; i += 4) {
        line.write(map[int.parse(code.substring(i, i + 4), radix: 16)] ?? '');
      }
    }
    if (line.isNotEmpty) out.writeln(line);
  }
  return out.toString();
}

Map<int, String> _cmap(String text) {
  final map = <int, String>{};
  for (final block in RegExp(
    r'beginbfchar([\s\S]*?)endbfchar',
  ).allMatches(text)) {
    final codes = RegExp(
      r'<([0-9A-Fa-f]+)>',
    ).allMatches(block[1]!).map((m) => m[1]!).toList();
    for (var i = 0; i + 1 < codes.length; i += 2) {
      map[int.parse(codes[i], radix: 16)] = String.fromCharCodes(
        _utf16(codes[i + 1]),
      );
    }
  }
  for (final block in RegExp(
    r'beginbfrange([\s\S]*?)endbfrange',
  ).allMatches(text)) {
    for (final row in RegExp(
      r'<([0-9A-Fa-f]+)>\s*<([0-9A-Fa-f]+)>\s*<([0-9A-Fa-f]+)>',
    ).allMatches(block[1]!)) {
      final from = int.parse(row[1]!, radix: 16);
      final to = int.parse(row[2]!, radix: 16);
      final base = _utf16(row[3]!).first;
      for (var code = from; code <= to; code++) {
        map[code] = String.fromCharCode(base + code - from);
      }
    }
  }
  return map;
}

List<int> _utf16(String hex) => [
  for (var i = 0; i + 4 <= hex.length; i += 4)
    int.parse(hex.substring(i, i + 4), radix: 16),
];

bool _isArabic(int rune) =>
    (rune >= 0x0620 && rune <= 0x065F) || (rune >= 0xFE70 && rune <= 0xFEFC);

String _letter(int rune) {
  for (final (from, to, base) in _arabicForms) {
    if (rune >= from && rune <= to) return base;
  }
  return String.fromCharCode(rune);
}

/// Restores the Arabic the PDF stores after shaping: each right-to-left run is
/// written in visual order, so it is reversed, and presentation forms are
/// mapped back to the letters a reader sees. Extracted text is then compared
/// as typed, which also catches broken (isolated or substituted) letters.
String normalizeArabicForms(String text) {
  final out = StringBuffer();
  var run = <int>[];
  void flush() {
    for (final rune in run.reversed) {
      out.write(_letter(rune));
    }
    run = [];
  }

  for (final rune in text.runes) {
    if (_isArabic(rune)) {
      run.add(rune);
    } else {
      flush();
      out.writeCharCode(rune);
    }
  }
  flush();
  return out.toString();
}

/// Extracted text without layout spaces, to assert order independent of the
/// PDF's word spacing.
String squash(String text) => text.replaceAll(RegExp(r'\s+'), '');

/// Unicode NFKC data for U+FE70–U+FEFC (presentation forms to letters).
const _arabicForms = <(int, int, String)>[
  (0xFE70, 0xFE70, '\u0020\u064B'),
  (0xFE71, 0xFE71, '\u0640\u064B'),
  (0xFE72, 0xFE72, '\u0020\u064C'),
  (0xFE74, 0xFE74, '\u0020\u064D'),
  (0xFE76, 0xFE76, '\u0020\u064E'),
  (0xFE77, 0xFE77, '\u0640\u064E'),
  (0xFE78, 0xFE78, '\u0020\u064F'),
  (0xFE79, 0xFE79, '\u0640\u064F'),
  (0xFE7A, 0xFE7A, '\u0020\u0650'),
  (0xFE7B, 0xFE7B, '\u0640\u0650'),
  (0xFE7C, 0xFE7C, '\u0020\u0651'),
  (0xFE7D, 0xFE7D, '\u0640\u0651'),
  (0xFE7E, 0xFE7E, '\u0020\u0652'),
  (0xFE7F, 0xFE7F, '\u0640\u0652'),
  (0xFE80, 0xFE80, '\u0621'),
  (0xFE81, 0xFE82, '\u0622'),
  (0xFE83, 0xFE84, '\u0623'),
  (0xFE85, 0xFE86, '\u0624'),
  (0xFE87, 0xFE88, '\u0625'),
  (0xFE89, 0xFE8C, '\u0626'),
  (0xFE8D, 0xFE8E, '\u0627'),
  (0xFE8F, 0xFE92, '\u0628'),
  (0xFE93, 0xFE94, '\u0629'),
  (0xFE95, 0xFE98, '\u062A'),
  (0xFE99, 0xFE9C, '\u062B'),
  (0xFE9D, 0xFEA0, '\u062C'),
  (0xFEA1, 0xFEA4, '\u062D'),
  (0xFEA5, 0xFEA8, '\u062E'),
  (0xFEA9, 0xFEAA, '\u062F'),
  (0xFEAB, 0xFEAC, '\u0630'),
  (0xFEAD, 0xFEAE, '\u0631'),
  (0xFEAF, 0xFEB0, '\u0632'),
  (0xFEB1, 0xFEB4, '\u0633'),
  (0xFEB5, 0xFEB8, '\u0634'),
  (0xFEB9, 0xFEBC, '\u0635'),
  (0xFEBD, 0xFEC0, '\u0636'),
  (0xFEC1, 0xFEC4, '\u0637'),
  (0xFEC5, 0xFEC8, '\u0638'),
  (0xFEC9, 0xFECC, '\u0639'),
  (0xFECD, 0xFED0, '\u063A'),
  (0xFED1, 0xFED4, '\u0641'),
  (0xFED5, 0xFED8, '\u0642'),
  (0xFED9, 0xFEDC, '\u0643'),
  (0xFEDD, 0xFEE0, '\u0644'),
  (0xFEE1, 0xFEE4, '\u0645'),
  (0xFEE5, 0xFEE8, '\u0646'),
  (0xFEE9, 0xFEEC, '\u0647'),
  (0xFEED, 0xFEEE, '\u0648'),
  (0xFEEF, 0xFEF0, '\u0649'),
  (0xFEF1, 0xFEF4, '\u064A'),
  (0xFEF5, 0xFEF6, '\u0644\u0622'),
  (0xFEF7, 0xFEF8, '\u0644\u0623'),
  (0xFEF9, 0xFEFA, '\u0644\u0625'),
  (0xFEFB, 0xFEFC, '\u0644\u0627'),
];
