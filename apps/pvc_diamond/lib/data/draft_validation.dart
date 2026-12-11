import 'dart:convert';
import 'package:pvc_engine/pvc_engine.dart';

void validateDraft(Map<String, Object?> j) {
  if (j['editor'] is! String ||
      (j['editor'] as String).length > 100000 ||
      j['savedJson'] is! String ||
      (j['savedTitle'] != null && j['savedTitle'] is! String) ||
      (j['savedId'] != null &&
          (j['savedId'] is! int || (j['savedId'] as int) <= 0))) {
    throw const FormatException('Invalid draft');
  }
  systemDefinitionFromJson(Map<String, Object?>.from(j['system'] as Map));
  final e = jsonDecode(j['editor'] as String) as Map;
  for (final k in ['width', 'height', 'quantity', 'glass']) {
    if (e[k] is! String || (e[k] as String).length > 200) {
      throw const FormatException('Invalid draft field');
    }
  }
  if (e['unit'] is! int || (e['unit'] as int) < 0 || (e['unit'] as int) > 1) {
    throw const FormatException('Invalid draft unit');
  }
  final cols = e['columns'] as List;
  if (cols.isEmpty || cols.length > 6) {
    throw const FormatException('Invalid draft grid');
  }
  void span(Map v) {
    if (v['size'] is! String ||
        (v['size'] as String).length > 200 ||
        v['entered'] is! bool ||
        v['locked'] is! bool) {
      throw const FormatException('Invalid draft span');
    }
  }

  for (final c in cols) {
    span(c as Map);
    final rows = c['rows'] as List;
    if (rows.isEmpty || rows.length > 4) {
      throw const FormatException('Invalid draft rows');
    }
    for (final r in rows) {
      span(r as Map);
      if (r['opening'] is! int ||
          (r['opening'] as int) < 0 ||
          (r['opening'] as int) >= OpeningMode.values.length) {
        throw const FormatException('Invalid draft opening');
      }
    }
  }
}
