// Golden-case runner: compares workshop/reference cases with the engine.
//
// Usage (from packages/pvc_engine):
//   dart run bin/golden.dart [--formulas <formulas.json>] <case.json | folder> [more paths...]
//
// --formulas: a JSON list of system formulas ({"target", "formula"}, as in a
// catalogue version). Window cases that have no `formulas` of their own are
// then calculated with them (plan W1.4); other products are unaffected.
//
// A folder is searched recursively for *.json files, in sorted order.
// Exit code: 0 when every case matches, 1 when any case differs, is
// unsupported or invalid, 64 for a usage error.
//
// File reading lives here only; the engine itself never touches files.
import 'dart:convert';
import 'dart:io';

import 'package:pvc_engine/pvc_engine.dart';

Future<void> main(List<String> args) async {
  exitCode = await runGolden(args, stdout);
}

/// Reads and strictly parses one case file (UTF-8 JSON).
Future<GoldenCase> loadGoldenCaseFile(String path) async =>
    parseGoldenCase(await File(path).readAsString());

/// Runs every case found in [args] and writes an Arabic report to [out].
/// Returns the process exit code.
Future<int> runGolden(List<String> args, StringSink out) async {
  const usage =
      'الاستعمال: dart run bin/golden.dart [--formulas <معادلات.json>] '
      '<ملف.json | مجلد> ...';
  final paths = <String>[];
  FormulaSet? formulas;
  for (var i = 0; i < args.length; i++) {
    if (args[i] != '--formulas') {
      paths.add(args[i]);
      continue;
    }
    if (formulas != null || i + 1 >= args.length) {
      out.writeln(usage);
      return 64;
    }
    final file = args[++i];
    try {
      formulas = FormulaSet.fromJson(
        jsonDecode(await File(file).readAsString()),
      );
    } on FormatException catch (e) {
      out.writeln('ملف المعادلات غير صالح: $file');
      out.writeln('  ${e.message}');
      return 64;
    } on FileSystemException catch (e) {
      out.writeln('تعذّرت قراءة ملف المعادلات $file (${e.message})');
      return 64;
    }
    out.writeln(
      'المعادلات من $file: '
      '${formulas.formulas.map((f) => '${f.id} (${f.target.labelAr})').join('، ')}',
    );
  }
  if (paths.isEmpty) {
    out.writeln(usage);
    return 64;
  }

  final files = <String>[];
  for (final path in paths) {
    final type = FileSystemEntity.typeSync(path);
    if (type == FileSystemEntityType.file) {
      files.add(path);
    } else if (type == FileSystemEntityType.directory) {
      final found =
          Directory(path)
              .listSync(recursive: true)
              .whereType<File>()
              .map((f) => f.path)
              .where((p) => p.toLowerCase().endsWith('.json'))
              .toList()
            ..sort();
      if (found.isEmpty) out.writeln('لا توجد ملفات .json في: $path');
      files.addAll(found);
    } else {
      out.writeln('المسار غير موجود: $path');
      return 64;
    }
  }

  var matched = 0, mismatched = 0, unsupported = 0, invalid = 0;
  for (final file in files) {
    final GoldenCase goldenCase;
    try {
      goldenCase = await loadGoldenCaseFile(file);
    } on FormatException catch (e) {
      invalid++;
      out.writeln('$file: ملف غير صالح');
      out.writeln('  ${e.message}');
      continue;
    } on FileSystemException catch (e) {
      invalid++;
      out.writeln('$file: تعذّرت القراءة (${e.message})');
      continue;
    }
    final report = compareGoldenCase(goldenCase, formulas: formulas);
    switch (report.status) {
      case GoldenStatus.match:
        matched++;
      case GoldenStatus.mismatch:
        mismatched++;
      case GoldenStatus.unsupported:
        unsupported++;
    }
    out.write(report.toArabicText());
  }

  out.writeln(
    'الملخص: عدد الحالات ${files.length} — طابقت $matched، اختلفت $mismatched، '
    'غير مدعومة $unsupported، غير صالحة $invalid.',
  );
  return files.isNotEmpty && matched == files.length ? 0 : 1;
}
