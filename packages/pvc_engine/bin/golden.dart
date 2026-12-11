// Golden-case runner: compares workshop/reference cases with the engine.
//
// Usage (from packages/pvc_engine):
//   dart run bin/golden.dart <case.json | folder> [more paths...]
//
// A folder is searched recursively for *.json files, in sorted order.
// Exit code: 0 when every case matches, 1 when any case differs, is
// unsupported or invalid, 64 for a usage error.
//
// File reading lives here only; the engine itself never touches files.
import 'dart:io';

import 'package:pvc_engine/pvc_engine.dart';

Future<void> main(List<String> args) async {
  exitCode = await runGolden(args, stdout);
}

/// Reads and strictly parses one case file (UTF-8 JSON).
Future<GoldenCase> loadGoldenCaseFile(String path) async =>
    parseGoldenCase(await File(path).readAsString());

/// Runs every case found in [paths] and writes an Arabic report to [out].
/// Returns the process exit code.
Future<int> runGolden(List<String> paths, StringSink out) async {
  if (paths.isEmpty) {
    out.writeln('الاستعمال: dart run bin/golden.dart <ملف.json | مجلد> ...');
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
    final report = compareGoldenCase(goldenCase);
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
