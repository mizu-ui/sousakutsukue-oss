/// Schema version constants and DDL for Stage 23 AI proposal & audit tables.
///
/// Design invariants:
/// - Existing legacy library v3 and editor project v2 remain readable and
///   writable by GUI and read-only CLI without automatic migration.
/// - Explicit migration upgrades legacy v3 -> v4 or editor project v2 -> v3
///   by adding ONLY the `ai_*` tables and immutability triggers below.
/// - None of the `ai_*` tables attach `editor_touch_*` triggers so AI proposal
///   writes never mutate `editor_state.ticket` / `dirty` (author manuscript
///   generation stays strictly separated from AI proposal generation).
/// - References from `ai_proposals` to author `nodes`/`documents` are stored
///   as immutable evidence IDs without restrictive FKs so author deletion or
///   trash operations are never blocked and proposal evidence is never lost.
const int legacyProposalSchemaVersion = 4;
const int editorProjectProposalVersion = 3;

const String aiProposalSchema = '''
CREATE TABLE ai_content_blobs(
  sha256 TEXT PRIMARY KEY,
  utf16_length INTEGER NOT NULL CHECK(utf16_length>=0),
  body_fingerprint TEXT NOT NULL,
  body TEXT NOT NULL,
  created_at TEXT NOT NULL
);

CREATE TABLE ai_change_sets(
  id TEXT PRIMARY KEY,
  work_id TEXT NOT NULL,
  project_id TEXT,
  agent_name TEXT NOT NULL,
  session_id TEXT NOT NULL,
  summary TEXT NOT NULL,
  request_ref TEXT,
  status TEXT NOT NULL CHECK(status IN ('drafting','submitted')),
  generation INTEGER NOT NULL DEFAULT 1 CHECK(generation>=1),
  schema_version INTEGER NOT NULL,
  source_origin_seal TEXT,
  source_editor_ticket INTEGER,
  created_request_id TEXT NOT NULL,
  submitted_at TEXT,
  submitted_request_id TEXT,
  submitted_digest TEXT,
  parent_change_set_id TEXT REFERENCES ai_change_sets(id),
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL
);

CREATE TABLE ai_proposals(
  id TEXT PRIMARY KEY,
  change_set_id TEXT NOT NULL REFERENCES ai_change_sets(id),
  work_id TEXT NOT NULL,
  kind TEXT NOT NULL CHECK(kind IN ('edit_document','create_document')),
  target_document_id TEXT,
  proposed_document_id TEXT,
  parent_folder_id TEXT,
  proposed_position INTEGER,
  proposed_title TEXT,
  current_version INTEGER NOT NULL DEFAULT 1 CHECK(current_version>=1),
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL
);
CREATE UNIQUE INDEX ai_proposals_unique_edit_target
  ON ai_proposals(change_set_id, target_document_id)
  WHERE kind='edit_document' AND target_document_id IS NOT NULL;
CREATE UNIQUE INDEX ai_proposals_unique_create_id
  ON ai_proposals(change_set_id, proposed_document_id)
  WHERE kind='create_document' AND proposed_document_id IS NOT NULL;

CREATE TABLE ai_proposal_versions(
  proposal_id TEXT NOT NULL REFERENCES ai_proposals(id),
  version INTEGER NOT NULL CHECK(version>=1),
  rationale TEXT NOT NULL,
  agent_name TEXT NOT NULL,
  request_id TEXT NOT NULL,
  base_committed_revision INTEGER,
  base_read_revision INTEGER,
  base_source_kind TEXT,
  base_draft_id TEXT,
  base_draft_updated_at TEXT,
  base_body_sha256 TEXT REFERENCES ai_content_blobs(sha256),
  base_body_fingerprint TEXT,
  base_utf16_length INTEGER,
  base_body_is_null INTEGER NOT NULL DEFAULT 0 CHECK(base_body_is_null IN (0,1)),
  base_origin_seal TEXT,
  base_editor_ticket INTEGER,
  base_decorations_json TEXT,
  proposed_title TEXT,
  proposed_body_sha256 TEXT NOT NULL REFERENCES ai_content_blobs(sha256),
  proposed_body_fingerprint TEXT NOT NULL,
  proposed_utf16_length INTEGER NOT NULL CHECK(proposed_utf16_length>=0),
  proposed_decorations_json TEXT,
  conflict_check_json TEXT NOT NULL,
  created_at TEXT NOT NULL,
  PRIMARY KEY(proposal_id, version)
);

CREATE TABLE ai_audit_events(
  id TEXT PRIMARY KEY,
  occurred_at TEXT NOT NULL,
  session_id TEXT NOT NULL,
  agent_name TEXT NOT NULL,
  change_set_id TEXT REFERENCES ai_change_sets(id),
  operation TEXT NOT NULL,
  work_id TEXT,
  document_id TEXT,
  proposed_document_id TEXT,
  proposal_id TEXT,
  proposal_version INTEGER,
  request_id TEXT,
  outcome TEXT NOT NULL CHECK(outcome IN ('success','failure')),
  error_code TEXT,
  before_identity_json TEXT,
  after_identity_json TEXT,
  detail_json TEXT
);
CREATE INDEX ai_audit_events_session_idx ON ai_audit_events(session_id, occurred_at, id);
CREATE INDEX ai_audit_events_cs_idx ON ai_audit_events(change_set_id, occurred_at, id);

CREATE TABLE ai_idempotency_keys(
  request_id TEXT PRIMARY KEY,
  command TEXT NOT NULL,
  payload_sha256 TEXT NOT NULL,
  response_json TEXT NOT NULL,
  created_at TEXT NOT NULL
);

CREATE TRIGGER ai_content_blobs_no_update BEFORE UPDATE ON ai_content_blobs
BEGIN
  SELECT RAISE(ABORT, 'ai_content_blobs is immutable');
END;
CREATE TRIGGER ai_content_blobs_no_delete BEFORE DELETE ON ai_content_blobs
BEGIN
  SELECT RAISE(ABORT, 'ai_content_blobs is immutable');
END;

CREATE TRIGGER ai_idempotency_keys_no_update BEFORE UPDATE ON ai_idempotency_keys
BEGIN
  SELECT RAISE(ABORT, 'ai_idempotency_keys is immutable');
END;
CREATE TRIGGER ai_idempotency_keys_no_delete BEFORE DELETE ON ai_idempotency_keys
BEGIN
  SELECT RAISE(ABORT, 'ai_idempotency_keys is immutable');
END;

CREATE TRIGGER ai_audit_events_no_update BEFORE UPDATE ON ai_audit_events
BEGIN
  SELECT RAISE(ABORT, 'ai_audit_events is append-only');
END;
CREATE TRIGGER ai_audit_events_no_delete BEFORE DELETE ON ai_audit_events
BEGIN
  SELECT RAISE(ABORT, 'ai_audit_events is append-only');
END;

CREATE TRIGGER ai_proposal_versions_no_update BEFORE UPDATE ON ai_proposal_versions
BEGIN
  SELECT RAISE(ABORT, 'ai_proposal_versions is append-only');
END;
CREATE TRIGGER ai_proposal_versions_no_delete BEFORE DELETE ON ai_proposal_versions
BEGIN
  SELECT RAISE(ABORT, 'ai_proposal_versions is append-only');
END;
CREATE TRIGGER ai_proposal_versions_no_insert_submitted BEFORE INSERT ON ai_proposal_versions
WHEN EXISTS (
  SELECT 1 FROM ai_proposals p
  JOIN ai_change_sets cs ON cs.id = p.change_set_id
  WHERE p.id = NEW.proposal_id AND cs.status = 'submitted'
)
BEGIN
  SELECT RAISE(ABORT, 'cannot add version to submitted change set');
END;

CREATE TRIGGER ai_proposals_no_insert_submitted BEFORE INSERT ON ai_proposals
WHEN EXISTS (
  SELECT 1 FROM ai_change_sets cs WHERE cs.id = NEW.change_set_id AND cs.status = 'submitted'
)
BEGIN
  SELECT RAISE(ABORT, 'cannot add proposal to submitted change set');
END;
CREATE TRIGGER ai_proposals_no_reparent BEFORE UPDATE OF change_set_id ON ai_proposals
WHEN OLD.change_set_id != NEW.change_set_id
BEGIN
  SELECT RAISE(ABORT, 'cannot move proposal between change sets');
END;
CREATE TRIGGER ai_proposals_no_update_submitted BEFORE UPDATE ON ai_proposals
WHEN EXISTS (
  SELECT 1 FROM ai_change_sets cs WHERE cs.id = OLD.change_set_id AND cs.status = 'submitted'
)
BEGIN
  SELECT RAISE(ABORT, 'submitted proposal is immutable');
END;
CREATE TRIGGER ai_proposals_no_delete_submitted BEFORE DELETE ON ai_proposals
WHEN EXISTS (
  SELECT 1 FROM ai_change_sets cs WHERE cs.id = OLD.change_set_id AND cs.status = 'submitted'
)
BEGIN
  SELECT RAISE(ABORT, 'submitted proposal is immutable');
END;

CREATE TRIGGER ai_change_sets_no_update_submitted BEFORE UPDATE ON ai_change_sets
WHEN OLD.status = 'submitted'
BEGIN
  SELECT RAISE(ABORT, 'submitted change set is immutable');
END;
CREATE TRIGGER ai_change_sets_no_delete_submitted BEFORE DELETE ON ai_change_sets
WHEN OLD.status = 'submitted'
BEGIN
  SELECT RAISE(ABORT, 'submitted change set is immutable');
END;
''';
