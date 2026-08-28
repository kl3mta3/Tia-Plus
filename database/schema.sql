PRAGMA foreign_keys = ON;

CREATE TABLE domains (
  id INTEGER PRIMARY KEY,
  code TEXT NOT NULL UNIQUE,
  name TEXT NOT NULL,
  exam_weight REAL NOT NULL CHECK (exam_weight > 0 AND exam_weight < 1)
);

CREATE TABLE objectives (
  id INTEGER PRIMARY KEY,
  code TEXT NOT NULL UNIQUE,
  domain_id INTEGER NOT NULL REFERENCES domains(id),
  title TEXT NOT NULL,
  target_question_count INTEGER NOT NULL CHECK (target_question_count > 0)
);

CREATE TABLE sources (
  id TEXT PRIMARY KEY,
  title TEXT NOT NULL,
  publisher TEXT NOT NULL,
  url TEXT NOT NULL,
  source_type TEXT NOT NULL,
  usage_note TEXT NOT NULL,
  verified_on TEXT NOT NULL
);

-- Pack-level values the app needs at runtime that manifest.json cannot supply
-- them from: manifest.json is a build artifact, present in a local checkout
-- of this repo, but never bundled as a Flutter asset and never part of the
-- on-demand GitHub-release download — for any real distribution path, this
-- database file is the only pack-associated artifact guaranteed to exist.
-- Every builder writes its own rows into this table independently; nothing
-- about how one pack populates it is shared with any other.
CREATE TABLE pack_meta (
  key   TEXT PRIMARY KEY,
  value TEXT NOT NULL
);

CREATE TABLE questions (
  id TEXT PRIMARY KEY,
  stable_id TEXT NOT NULL,
  revision INTEGER NOT NULL DEFAULT 1,
  objective_id INTEGER NOT NULL REFERENCES objectives(id),
  topic TEXT NOT NULL,
  question_type TEXT NOT NULL CHECK (question_type IN (
    'single_choice','multiple_response','ordering','matching','drag_drop',
    'chart_interpretation','multi_part','hotspot_dropdown'
  )),
  difficulty TEXT NOT NULL CHECK (difficulty IN ('easy','medium','hard')),
  stem TEXT NOT NULL,
  explanation TEXT NOT NULL,
  review_status TEXT NOT NULL,
  sme_status TEXT NOT NULL,
  content_fingerprint TEXT NOT NULL UNIQUE,
  created_at TEXT NOT NULL,
  UNIQUE(stable_id, revision)
);

CREATE TABLE answer_options (
  id INTEGER PRIMARY KEY,
  question_id TEXT NOT NULL REFERENCES questions(id),
  option_key TEXT NOT NULL,
  option_text TEXT NOT NULL,
  is_correct INTEGER NOT NULL CHECK (is_correct IN (0,1)),
  display_order INTEGER NOT NULL,
  rationale TEXT NOT NULL,
  UNIQUE(question_id, option_key),
  UNIQUE(question_id, display_order)
);

CREATE TABLE question_sources (
  question_id TEXT NOT NULL REFERENCES questions(id),
  source_id TEXT NOT NULL REFERENCES sources(id),
  support_note TEXT NOT NULL,
  PRIMARY KEY(question_id, source_id)
);

CREATE TABLE pbq_payloads (
  question_id TEXT PRIMARY KEY REFERENCES questions(id),
  interaction_type TEXT NOT NULL CHECK (interaction_type IN (
    'ordering','matching','drag_drop','chart_interpretation','multi_part','hotspot_dropdown'
  )),
  instructions TEXT NOT NULL,
  stimulus_json TEXT NOT NULL,
  interaction_json TEXT NOT NULL,
  correct_response_json TEXT NOT NULL,
  scoring_json TEXT NOT NULL,
  accessibility_text TEXT NOT NULL,
  estimated_minutes INTEGER NOT NULL CHECK (estimated_minutes BETWEEN 2 AND 15)
);

CREATE TABLE reviews (
  id INTEGER PRIMARY KEY,
  question_id TEXT NOT NULL REFERENCES questions(id),
  review_type TEXT NOT NULL,
  reviewer TEXT NOT NULL,
  result TEXT NOT NULL CHECK (result IN ('pass','fail','needs_review')),
  notes TEXT NOT NULL,
  reviewed_at TEXT NOT NULL
);

CREATE TABLE exam_instances (
  id TEXT PRIMARY KEY,
  title TEXT NOT NULL,
  mode TEXT NOT NULL,
  duration_seconds INTEGER,
  created_at TEXT NOT NULL,
  completed_at TEXT
);

CREATE TABLE exam_instance_questions (
  exam_instance_id TEXT NOT NULL REFERENCES exam_instances(id),
  question_id TEXT NOT NULL REFERENCES questions(id),
  position INTEGER NOT NULL,
  PRIMARY KEY(exam_instance_id, position),
  UNIQUE(exam_instance_id, question_id)
);

CREATE TABLE attempts (
  id TEXT PRIMARY KEY,
  exam_instance_id TEXT NOT NULL REFERENCES exam_instances(id),
  started_at TEXT NOT NULL,
  paused_at TEXT,
  finished_at TEXT,
  elapsed_seconds INTEGER NOT NULL DEFAULT 0,
  status TEXT NOT NULL CHECK (status IN ('in_progress','paused','completed','abandoned')),
  score_percent REAL
);

CREATE TABLE responses (
  attempt_id TEXT NOT NULL REFERENCES attempts(id),
  question_id TEXT NOT NULL REFERENCES questions(id),
  response_json TEXT NOT NULL,
  is_correct INTEGER,
  points_earned REAL,
  points_possible REAL NOT NULL DEFAULT 1,
  answered_at TEXT,
  PRIMARY KEY(attempt_id, question_id)
);

CREATE INDEX idx_questions_objective ON questions(objective_id);
CREATE INDEX idx_questions_topic ON questions(topic);
CREATE INDEX idx_responses_question ON responses(question_id);
