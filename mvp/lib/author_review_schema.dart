/// Schema version constants and DDL for Stage 24 author-only review,
/// partial adoption, persistent Undo/Redo, and decision confirmation tables.
///
/// Design invariants:
/// - Existing legacy library v3/v4 and editor project v2/v3 remain readable
///   and writable without automatic migration.
/// - Explicit migration upgrades legacy v4 -> v5 or editor project v3 -> v4
///   by adding ONLY the `author_*` tables and triggers below, without altering
///   any Stage 23 `ai_*` tables or their 15 immutability triggers.
/// - `author_content_blobs` and `author_proposal_events` are strictly
///   immutable/append-only (enforced by SQLite BEFORE UPDATE/DELETE triggers).
/// - `author_proposal_states` is a deterministic projection of
///   `author_proposal_events`; every author operation verifies that the
///   projection matches full event replay before mutating anything.
/// - Effective author state is never overwritten by `conflict_blocked` events
///   (conflicts are recorded as separate append-only events and surfaced via
///   `last_conflict_event_id`), preventing illegal post-conflict transitions.
const int legacyAuthorReviewSchemaVersion = 5;
const int editorProjectAuthorReviewVersion = 4;

const String authorReviewSchema = '''
CREATE TABLE author_content_blobs(
  sha256 TEXT PRIMARY KEY,
  utf16_length INTEGER NOT NULL CHECK(utf16_length>=0),
  body_fingerprint TEXT NOT NULL,
  body TEXT NOT NULL,
  created_at TEXT NOT NULL
);

CREATE TABLE author_proposal_events(
  id TEXT PRIMARY KEY,
  seq INTEGER NOT NULL UNIQUE CHECK(seq>=1),
  batch_id TEXT,
  request_id TEXT NOT NULL UNIQUE,
  payload_sha256 TEXT NOT NULL,
  occurred_at TEXT NOT NULL,
  operation TEXT NOT NULL CHECK(operation IN (
    'apply',
    'partial_apply',
    'reject',
    'undo',
    'redo',
    'confirm',
    'unconfirm',
    'conflict_blocked'
  )),
  change_set_id TEXT NOT NULL REFERENCES ai_change_sets(id),
  proposal_id TEXT NOT NULL REFERENCES ai_proposals(id),
  proposal_version INTEGER NOT NULL CHECK(proposal_version>=1),
  target_document_id TEXT,
  selected_hunks_json TEXT,
  before_revision INTEGER,
  after_revision INTEGER,
  before_body_sha256 TEXT REFERENCES author_content_blobs(sha256),
  before_body_is_null INTEGER NOT NULL DEFAULT 0 CHECK(before_body_is_null IN (0,1)),
  after_body_sha256 TEXT REFERENCES author_content_blobs(sha256),
  after_body_is_null INTEGER NOT NULL DEFAULT 0 CHECK(after_body_is_null IN (0,1)),
  before_references_json TEXT,
  after_references_json TEXT,
  before_node_state_json TEXT,
  after_node_state_json TEXT,
  target_event_id TEXT REFERENCES author_proposal_events(id),
  outcome TEXT NOT NULL CHECK(outcome IN ('success','conflict','failure')),
  conflict_code TEXT,
  reason TEXT,
  detail_json TEXT
);
CREATE INDEX author_proposal_events_proposal_idx
  ON author_proposal_events(proposal_id, seq);
CREATE INDEX author_proposal_events_cs_idx
  ON author_proposal_events(change_set_id, seq);

CREATE TABLE author_proposal_states(
  proposal_id TEXT PRIMARY KEY REFERENCES ai_proposals(id),
  change_set_id TEXT NOT NULL REFERENCES ai_change_sets(id),
  state TEXT NOT NULL CHECK(state IN (
    'pending',
    'applied_unconfirmed',
    'undone_unconfirmed',
    'rejected_unconfirmed',
    'applied_confirmed',
    'rejected_confirmed'
  )),
  last_effective_event_id TEXT REFERENCES author_proposal_events(id),
  last_applied_event_id TEXT REFERENCES author_proposal_events(id),
  last_conflict_event_id TEXT REFERENCES author_proposal_events(id),
  last_conflict_code TEXT,
  created_document_id TEXT,
  selected_hunks_json TEXT,
  updated_at TEXT NOT NULL
);

CREATE TRIGGER author_content_blobs_no_update BEFORE UPDATE ON author_content_blobs
BEGIN
  SELECT RAISE(ABORT, 'author_content_blobs is immutable');
END;
CREATE TRIGGER author_content_blobs_no_delete BEFORE DELETE ON author_content_blobs
BEGIN
  SELECT RAISE(ABORT, 'author_content_blobs is immutable');
END;

CREATE TRIGGER author_proposal_events_no_update BEFORE UPDATE ON author_proposal_events
BEGIN
  SELECT RAISE(ABORT, 'author_proposal_events is append-only');
END;
CREATE TRIGGER author_proposal_events_no_delete BEFORE DELETE ON author_proposal_events
BEGIN
  SELECT RAISE(ABORT, 'author_proposal_events is append-only');
END;
''';

/// Additional `editor_touch_*` triggers installed on editor_project v4 so
/// author review decisions advance `editor_state.ticket` deterministically,
/// while AI `ai_*` writes continue to leave `editor_state.ticket` untouched.
const String authorReviewEditorTouchTriggers = '''
CREATE TRIGGER editor_touch_author_content_blobs_insert AFTER INSERT ON "author_content_blobs"
BEGIN
  UPDATE editor_state SET dirty=1 WHERE slot=1 AND dirty=0;
END;
CREATE TRIGGER editor_touch_author_content_blobs_update AFTER UPDATE ON "author_content_blobs"
BEGIN
  UPDATE editor_state SET dirty=1 WHERE slot=1 AND dirty=0;
END;
CREATE TRIGGER editor_touch_author_content_blobs_delete AFTER DELETE ON "author_content_blobs"
BEGIN
  UPDATE editor_state SET dirty=1 WHERE slot=1 AND dirty=0;
END;
CREATE TRIGGER editor_touch_author_proposal_events_insert AFTER INSERT ON "author_proposal_events"
BEGIN
  UPDATE editor_state SET dirty=1 WHERE slot=1 AND dirty=0;
END;
CREATE TRIGGER editor_touch_author_proposal_events_update AFTER UPDATE ON "author_proposal_events"
BEGIN
  UPDATE editor_state SET dirty=1 WHERE slot=1 AND dirty=0;
END;
CREATE TRIGGER editor_touch_author_proposal_events_delete AFTER DELETE ON "author_proposal_events"
BEGIN
  UPDATE editor_state SET dirty=1 WHERE slot=1 AND dirty=0;
END;
CREATE TRIGGER editor_touch_author_proposal_states_insert AFTER INSERT ON "author_proposal_states"
BEGIN
  UPDATE editor_state SET dirty=1 WHERE slot=1 AND dirty=0;
END;
CREATE TRIGGER editor_touch_author_proposal_states_update AFTER UPDATE ON "author_proposal_states"
BEGIN
  UPDATE editor_state SET dirty=1 WHERE slot=1 AND dirty=0;
END;
CREATE TRIGGER editor_touch_author_proposal_states_delete AFTER DELETE ON "author_proposal_states"
BEGIN
  UPDATE editor_state SET dirty=1 WHERE slot=1 AND dirty=0;
END;
''';
