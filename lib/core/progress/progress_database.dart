import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';

/// One completed-or-in-progress exam session.
///
/// [questionStableIds] is the exact draw that session presented, in order,
/// what the Attempts UI needs to describe or later re-open one. Deliberately
/// carries no per-question correctness of its own: that lives in `answered`,
/// keyed by (examCode, stableId), which is the one place a question's history
/// is recorded regardless of which attempt(s) it was seen in.
class AttemptRecord {
  const AttemptRecord({
    required this.id,
    required this.examCode,
    required this.mode,
    required this.startedAt,
    required this.finishedAt,
    required this.scorePercent,
    required this.questionStableIds,
  });

  final int id;
  final String examCode;
  final String mode;
  final DateTime startedAt;
  final DateTime? finishedAt;
  final double? scorePercent;
  final List<String> questionStableIds;

  bool get isComplete => finishedAt != null;
}

/// One question's full progress record: see [ProgressDatabase.allProgress].
class QuestionProgress {
  const QuestionProgress({
    required this.firstAttemptCorrect,
    required this.timesSeen,
    required this.timesCorrect,
  });

  final bool firstAttemptCorrect;
  final int timesSeen;
  final int timesCorrect;
}

/// The learner's answer history, in a file the app owns and controls.
///
/// This is deliberately NOT stored inside a content pack's `questions.sqlite`:
/// that file is opened read-only everywhere it's touched, and
/// `ContentPackLocator` overwrites the installed copy whenever a content
/// update ships new bytes, which would silently destroy any history kept
/// there. This lives in its own file under the OS application-support
/// directory instead, so a content update can never touch it.
///
/// Keyed on (examCode, stableId), never on a question's `id`: `id` carries a
/// content revision suffix (`PK0005-11-001-R2`), so a revision bump orphans
/// every stored row with no error. `stableId` survives a rebuild. It is only
/// stable in *name*, though. A rebuild can rewrite a question's wording under
/// an unchanged `stableId`, so [contentFingerprint] is stored alongside it:
/// on the next encounter, a fingerprint mismatch means "this stableId now
/// means something else," and history for it is reset rather than kept.
class ProgressDatabase {
  ProgressDatabase._(this._db);

  final Database _db;

  static ProgressDatabase? _instance;

  /// Opens (or returns the already-open) progress database.
  ///
  /// Pass [directoryOverride] to redirect it. Tests must, since
  /// `getApplicationSupportDirectory()` throws `MissingPluginException` under
  /// `flutter test` (no platform channel implementation is registered there).
  /// Production code should never pass it.
  static Future<ProgressDatabase> open({Directory? directoryOverride}) async {
    if (_instance != null) return _instance!;
    final base = directoryOverride ?? await getApplicationSupportDirectory();
    final dir = Directory(
      '${base.path}${Platform.pathSeparator}progress',
    );
    await dir.create(recursive: true);
    final db = sqlite3.open(
      '${dir.path}${Platform.pathSeparator}progress.sqlite',
    );
    db.execute(_schema);
    return _instance = ProgressDatabase._(db);
  }

  /// Closes and forgets the cached instance. Test teardown only; production
  /// code has no reason to close a database it needs for the app's lifetime.
  static void resetForTest() {
    _instance?._db.close();
    _instance = null;
  }

  /// Records one answer to one question.
  ///
  /// The first time (examCode, stableId) is seen, that answer's correctness
  /// becomes the stored "first attempt" result and is never overwritten by a
  /// later attempt at the same content. First-attempt accuracy on unseen
  /// items is the only readiness signal that means anything, and it stops
  /// meaning anything the moment a retry can rewrite it. `timesSeen` and
  /// `lastSeen` do update on every encounter, retry included, and so does
  /// `timesCorrect` (whether or not THIS encounter was the first). The two
  /// together are what `lifetimeAccuracy` is built from, deliberately a
  /// different, more forgiving number than `firstAttemptAccuracy`: a retry
  /// getting something right is real progress and worth counting, it is just
  /// not evidence of exam readiness the way an unseen item is.
  ///
  /// If [contentFingerprint] differs from what's stored, the content behind
  /// this `stableId` has materially changed since it was last answered. This
  /// is now effectively a different question wearing the same name, so its
  /// history resets rather than being preserved or blended.
  void recordAnswer({
    required String examCode,
    required String stableId,
    required String contentFingerprint,
    required bool correct,
  }) {
    final now = DateTime.now().toUtc().toIso8601String();
    final existing = _db.select(
      'SELECT fingerprint FROM answered WHERE exam_code = ? AND stable_id = ?',
      [examCode, stableId],
    );
    if (existing.isEmpty || existing.first['fingerprint'] != contentFingerprint) {
      _db.execute(
        '''
        INSERT INTO answered (exam_code, stable_id, fingerprint, correct, first_seen, last_seen, times_seen, times_correct)
        VALUES (?, ?, ?, ?, ?, ?, 1, ?)
        ON CONFLICT(exam_code, stable_id) DO UPDATE SET
          fingerprint = excluded.fingerprint,
          correct = excluded.correct,
          first_seen = excluded.first_seen,
          last_seen = excluded.last_seen,
          times_seen = 1,
          times_correct = excluded.times_correct
        ''',
        [
          examCode,
          stableId,
          contentFingerprint,
          correct ? 1 : 0,
          now,
          now,
          correct ? 1 : 0,
        ],
      );
      return;
    }
    _db.execute(
      '''
      UPDATE answered
      SET last_seen = ?, times_seen = times_seen + 1, times_correct = times_correct + ?
      WHERE exam_code = ? AND stable_id = ?
      ''',
      [now, correct ? 1 : 0, examCode, stableId],
    );
  }

  /// `stableId`s in [examCode] whose stored first-attempt result was wrong.
  /// Replaces `ProgressStore.missedQuestionIds`. Unlike it, a
  /// `stableId` here leaves this set the moment its first-attempt result was
  /// actually correct, rather than only ever accumulating.
  Set<String> missedStableIds(String examCode) {
    final rows = _db.select(
      'SELECT stable_id FROM answered WHERE exam_code = ? AND correct = 0',
      [examCode],
    );
    return rows.map((r) => r['stable_id'] as String).toSet();
  }

  /// First-attempt accuracy in [examCode]: correct-on-first-try out of every
  /// `stableId` ever answered. This is the number the 80%-readiness rule from
  /// the review needs, lifetime accuracy (which would count a retry as a
  /// fresh data point) is a different, more forgiving number and answers a
  /// different question.
  ({int correct, int total}) firstAttemptAccuracy(String examCode) {
    final rows = _db.select(
      'SELECT correct FROM answered WHERE exam_code = ?',
      [examCode],
    );
    final total = rows.length;
    final correct = rows.where((r) => r['correct'] == 1).length;
    return (correct: correct, total: total);
  }

  /// Every `stableId` ever answered in [examCode], mapped to whether its
  /// first attempt was correct.
  ///
  /// Deliberately returns `stableId -> bool` rather than anything grouped by
  /// objective or domain: `answered` only knows `stable_id`, not what
  /// objective it belongs to, and duplicating that mapping into this schema
  /// would let it drift from the pack's own data. The caller, which already
  /// has the loaded `StudyQuestion` list, `stableId` and `objective` both,
  /// does that join.
  Map<String, bool> firstAttemptResults(String examCode) {
    final rows = _db.select(
      'SELECT stable_id, correct FROM answered WHERE exam_code = ?',
      [examCode],
    );
    return {
      for (final r in rows) r['stable_id'] as String: r['correct'] == 1,
    };
  }

  /// Lifetime accuracy in [examCode]: every recorded answer counts, retries
  /// included, a deliberately more forgiving number than
  /// [firstAttemptAccuracy], and not a substitute for it. See [recordAnswer]
  /// for why both are tracked.
  ({int correct, int total}) lifetimeAccuracy(String examCode) {
    final rows = _db.select(
      'SELECT COALESCE(SUM(times_correct), 0) AS c, COALESCE(SUM(times_seen), 0) AS t '
      'FROM answered WHERE exam_code = ?',
      [examCode],
    );
    final row = rows.first;
    return (correct: row['c'] as int, total: row['t'] as int);
  }

  /// Every `stableId`'s full progress record in [examCode].
  ///
  /// The one comprehensive read the Stats page is built on: it joins this
  /// against its own loaded `StudyQuestion` list (which carries `objective`,
  /// not tracked here, see [firstAttemptResults]) to break accuracy down by
  /// domain or objective, in memory, without `ProgressDatabase` needing any
  /// opinion on that grouping.
  Map<String, QuestionProgress> allProgress(String examCode) {
    final rows = _db.select(
      'SELECT stable_id, correct, times_seen, times_correct FROM answered WHERE exam_code = ?',
      [examCode],
    );
    return {
      for (final r in rows)
        r['stable_id'] as String: QuestionProgress(
          firstAttemptCorrect: r['correct'] == 1,
          timesSeen: r['times_seen'] as int,
          timesCorrect: r['times_correct'] as int,
        ),
    };
  }

  /// Starts one attempt and returns its id, to pass to [finishAttempt] later.
  /// [questionStableIds] is the exact draw this attempt presents, in order.
  int startAttempt({
    required String examCode,
    required String mode,
    required List<String> questionStableIds,
  }) {
    final now = DateTime.now().toUtc().toIso8601String();
    _db.execute(
      '''
      INSERT INTO attempt (exam_code, mode, started_at, question_ids)
      VALUES (?, ?, ?, ?)
      ''',
      [examCode, mode, now, jsonEncode(questionStableIds)],
    );
    return _db.lastInsertRowId;
  }

  /// Marks an attempt complete with its final score. Never called for an
  /// attempt the learner exited before finishing. `finishedAt` staying null
  /// on such a row IS the record of an abandoned attempt, not a defect to
  /// paper over with a fabricated score.
  void finishAttempt({required int attemptId, required double scorePercent}) {
    final now = DateTime.now().toUtc().toIso8601String();
    _db.execute(
      'UPDATE attempt SET finished_at = ?, score_pct = ? WHERE id = ?',
      [now, scorePercent, attemptId],
    );
  }

  /// The most recent attempts for [examCode], newest first.
  List<AttemptRecord> recentAttempts(String examCode, {int limit = 50}) {
    final rows = _db.select(
      '''
      SELECT id, exam_code, mode, started_at, finished_at, score_pct, question_ids
      FROM attempt WHERE exam_code = ? ORDER BY started_at DESC, id DESC LIMIT ?
      ''',
      [examCode, limit],
    );
    return rows
        .map(
          (r) => AttemptRecord(
            id: r['id'] as int,
            examCode: r['exam_code'] as String,
            mode: r['mode'] as String,
            startedAt: DateTime.parse(r['started_at'] as String),
            finishedAt: r['finished_at'] == null
                ? null
                : DateTime.parse(r['finished_at'] as String),
            scorePercent: (r['score_pct'] as num?)?.toDouble(),
            questionStableIds: (jsonDecode(r['question_ids'] as String) as List)
                .cast<String>(),
          ),
        )
        .toList(growable: false);
  }

  static const _schema = '''
    CREATE TABLE IF NOT EXISTS answered (
      exam_code   TEXT NOT NULL,
      stable_id   TEXT NOT NULL,
      fingerprint TEXT NOT NULL,
      correct     INTEGER NOT NULL,
      first_seen  TEXT NOT NULL,
      last_seen   TEXT NOT NULL,
      times_seen    INTEGER NOT NULL DEFAULT 1,
      times_correct INTEGER NOT NULL DEFAULT 0,
      PRIMARY KEY (exam_code, stable_id)
    );

    -- Full attempt history (per-exam score, timing, which questions were
    -- drawn) is not yet written to. The table exists now so the schema is
    -- settled; wiring `exam_session_page.dart` to populate it is scoped into
    -- the Attempts/Stats UI work, which touches that file anyway.
    CREATE TABLE IF NOT EXISTS attempt (
      id           INTEGER PRIMARY KEY AUTOINCREMENT,
      exam_code    TEXT NOT NULL,
      mode         TEXT NOT NULL,
      started_at   TEXT NOT NULL,
      finished_at  TEXT,
      score_pct    REAL,
      question_ids TEXT NOT NULL
    );
  ''';
}
