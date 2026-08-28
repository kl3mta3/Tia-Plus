import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';

import 'certification_product.dart';

class ContentPackLocator {
  static Future<String?> resolve(ExamDefinition exam) async {
    final relative = exam.contentRelativePath.replaceAll(
      '/',
      Platform.pathSeparator,
    );
    final executableDirectory = File(Platform.resolvedExecutable).parent.path;
    final workingDirectory = Directory.current.path;
    final candidates = [
      File(
        '$workingDirectory${Platform.pathSeparator}data${Platform.pathSeparator}content${Platform.pathSeparator}$relative${Platform.pathSeparator}questions.sqlite',
      ),
      File(
        '$executableDirectory${Platform.pathSeparator}data${Platform.pathSeparator}content${Platform.pathSeparator}$relative${Platform.pathSeparator}questions.sqlite',
      ),
      File(
        '$workingDirectory${Platform.pathSeparator}content${Platform.pathSeparator}$relative${Platform.pathSeparator}questions.sqlite',
      ),
      File(
        '$executableDirectory${Platform.pathSeparator}content${Platform.pathSeparator}$relative${Platform.pathSeparator}questions.sqlite',
      ),
    ];
    for (final candidate in candidates) {
      if (await candidate.exists() && isCompatible(candidate.path)) {
        return candidate.path;
      }
    }

    final installed = await installedFile(exam);

    // A newer bundled asset must win over whatever is already installed, so
    // this always re-checks against the current bundle rather than trusting
    // an installed copy just because it is structurally valid. The previous
    // version returned the installed copy immediately whenever it passed
    // isCompatible (right tables, >0 rows), which says nothing about
    // whether it is the CURRENT content, only that it is *a* valid pack. A
    // structurally-valid year-old copy passed that check forever, through
    // every subsequent rebuild, and only a full reinstall or a manually
    // cleared cache ever dislodged it. Comparing bytes against the bundle on
    // every resolve (effectively every app launch, via
    // ProductController.load -> refresh) is what makes "update the pack,
    // restart the app" actually work instead of silently not working.
    try {
      final data = await rootBundle.load(exam.assetPath);
      final bytes = data.buffer.asUint8List(
        data.offsetInBytes,
        data.lengthInBytes,
      );
      await syncFromBundle(installed, bytes);
      return isCompatible(installed.path) ? installed.path : null;
    } on FlutterError {
      // Nothing bundled for this exam, an on-demand-download-only pack.
      // There is no newer local copy to compare against, so the installed
      // copy (written by ContentPackInstaller.install, at the same path) is
      // the most current thing available; trust it if it is structurally
      // valid.
      if (await installed.exists() && isCompatible(installed.path)) {
        return installed.path;
      }
      return null;
    }
  }

  /// Writes [bundledBytes] to [installed] when they differ from what's
  /// already there (or nothing is there yet). Returns whether a write
  /// happened. Split out from [resolve] so the actual "is the installed copy
  /// stale" decision is directly testable without going
  /// through `resolve`'s dev-convenience filesystem candidates, which in any
  /// checkout of this repo find the real `data/content/...` files before
  /// ever reaching this code.
  @visibleForTesting
  static Future<bool> syncFromBundle(File installed, Uint8List bundledBytes) async {
    final currentBytes = await installed.exists()
        ? await installed.readAsBytes()
        : null;
    if (currentBytes != null && listEquals(currentBytes, bundledBytes)) {
      return false;
    }
    await installed.parent.create(recursive: true);
    await installed.writeAsBytes(bundledBytes, flush: true);
    return true;
  }

  static Future<File> installedFile(ExamDefinition exam) async {
    final relative = exam.contentRelativePath.replaceAll(
      '/',
      Platform.pathSeparator,
    );
    final support = await getApplicationSupportDirectory();
    return File(
      '${support.path}${Platform.pathSeparator}content${Platform.pathSeparator}$relative${Platform.pathSeparator}questions.sqlite',
    );
  }

  static bool isCompatible(String path) {
    Database? database;
    try {
      database = sqlite3.open(path, mode: OpenMode.readOnly);
      final tables = database
          .select("SELECT name FROM sqlite_master WHERE type = 'table'")
          .map((row) => row['name'] as String)
          .toSet();
      const requiredTables = {
        'domains',
        'objectives',
        'questions',
        'answer_options',
      };
      if (!tables.containsAll(requiredTables)) return false;
      final count = database.select('SELECT COUNT(*) AS total FROM questions');
      return (count.first['total'] as int) > 0;
    } on SqliteException {
      return false;
    } finally {
      database?.close();
    }
  }
}
