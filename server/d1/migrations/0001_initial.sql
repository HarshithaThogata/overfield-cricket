-- Initial Overfield Cricket schema for an empty D1 database.

CREATE TABLE users (
  id INTEGER PRIMARY KEY,
  username TEXT NOT NULL UNIQUE,
  name TEXT NOT NULL,
  salt TEXT NOT NULL,
  password_hash TEXT NOT NULL,
  contact TEXT,
  contact_type TEXT,
  created_at TEXT,
  suspended_at TEXT,
  terms_version TEXT,
  terms_accepted_at TEXT
);

CREATE TABLE recovery_codes (
  user_id INTEGER PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
  code_hash TEXT NOT NULL
);

CREATE TABLE sessions (
  token_hash TEXT PRIMARY KEY,
  user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  expires INTEGER NOT NULL
);

CREATE TABLE tournaments (
  id INTEGER PRIMARY KEY,
  owner INTEGER NOT NULL REFERENCES users(id),
  name TEXT NOT NULL,
  city TEXT NOT NULL,
  venue TEXT NOT NULL,
  format TEXT NOT NULL,
  date TEXT NOT NULL,
  details TEXT NOT NULL,
  source TEXT NOT NULL,
  status TEXT NOT NULL DEFAULT 'open' CHECK(status IN ('open','closed')),
  created_at TEXT NOT NULL,
  hidden_at TEXT,
  deadline TEXT,
  capacity INTEGER
);

CREATE TABLE applications (
  id INTEGER PRIMARY KEY,
  tournament INTEGER NOT NULL REFERENCES tournaments(id) ON DELETE CASCADE,
  user_id INTEGER NOT NULL REFERENCES users(id),
  team TEXT NOT NULL,
  contact TEXT NOT NULL,
  status TEXT NOT NULL DEFAULT 'pending' CHECK(status IN ('pending','accepted','declined')),
  created_at TEXT NOT NULL,
  decision_note TEXT NOT NULL DEFAULT '',
  decided_at TEXT,
  UNIQUE(tournament,user_id)
);

CREATE TABLE matches (
  id INTEGER PRIMARY KEY,
  owner INTEGER NOT NULL REFERENCES users(id),
  city TEXT NOT NULL,
  venue TEXT NOT NULL,
  home TEXT NOT NULL,
  away TEXT NOT NULL,
  date TEXT NOT NULL,
  home_score TEXT NOT NULL DEFAULT '',
  away_score TEXT NOT NULL DEFAULT '',
  status TEXT NOT NULL DEFAULT 'scheduled' CHECK(status IN ('scheduled','live','final')),
  note TEXT NOT NULL DEFAULT '',
  updated_at TEXT NOT NULL,
  hidden_at TEXT,
  deleted_at TEXT,
  tournament_id INTEGER REFERENCES tournaments(id),
  start_time TEXT NOT NULL DEFAULT '',
  coordinates TEXT NOT NULL DEFAULT '',
  stream_url TEXT NOT NULL DEFAULT '',
  player_of_match TEXT NOT NULL DEFAULT '',
  outcome TEXT CHECK(outcome IN ('home_win','away_win','tie','no_result'))
);

CREATE TABLE scoreboard_history (
  id INTEGER PRIMARY KEY,
  match_id INTEGER NOT NULL REFERENCES matches(id) ON DELETE CASCADE,
  home_score TEXT NOT NULL,
  away_score TEXT NOT NULL,
  status TEXT NOT NULL,
  note TEXT NOT NULL,
  updated_at TEXT NOT NULL,
  player_of_match TEXT NOT NULL DEFAULT '',
  outcome TEXT CHECK(outcome IN ('home_win','away_win','tie','no_result'))
);

CREATE TABLE coach_requests (
  request_day TEXT NOT NULL,
  user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  requests INTEGER NOT NULL,
  PRIMARY KEY (request_day, user_id)
);

CREATE TABLE listing_reports (
  id INTEGER PRIMARY KEY,
  kind TEXT NOT NULL CHECK(kind IN ('tournament','match')),
  target_id INTEGER NOT NULL,
  reporter_id INTEGER NOT NULL REFERENCES users(id),
  reason TEXT NOT NULL,
  detail TEXT NOT NULL,
  created_at TEXT NOT NULL,
  status TEXT NOT NULL DEFAULT 'pending' CHECK(status IN ('pending','dismissed','hidden','restored')),
  reviewed_at TEXT,
  reviewed_by INTEGER REFERENCES users(id)
);

CREATE TABLE listing_triage (
  kind TEXT NOT NULL,
  target_id INTEGER NOT NULL,
  claim TEXT NOT NULL,
  state TEXT NOT NULL CHECK(state IN ('working','ready','unavailable')),
  priority TEXT CHECK(priority IN ('normal','high')),
  summary TEXT,
  PRIMARY KEY(kind,target_id)
);

CREATE TABLE listing_triage_usage (
  day TEXT PRIMARY KEY,
  requests INTEGER NOT NULL
);

CREATE TABLE account_moderation (
  id INTEGER PRIMARY KEY,
  account_id INTEGER NOT NULL REFERENCES users(id),
  moderator_id INTEGER NOT NULL REFERENCES users(id),
  action TEXT NOT NULL CHECK(action IN ('suspend','restore')),
  occurred_at TEXT NOT NULL
);

CREATE INDEX scoreboard_history_match ON scoreboard_history(match_id, id);

CREATE INDEX sessions_expires ON sessions(expires);

CREATE INDEX tournaments_date ON tournaments(date);

CREATE INDEX tournaments_owner_date ON tournaments(owner, date);

CREATE INDEX applications_user_created ON applications(user_id, created_at);

CREATE INDEX matches_updated ON matches(updated_at);

CREATE UNIQUE INDEX listing_reports_pending
  ON listing_reports(kind, target_id, reporter_id) WHERE status='pending';

CREATE INDEX matches_tournament ON matches(tournament_id);

CREATE UNIQUE INDEX users_contact ON users(contact) WHERE contact IS NOT NULL;

CREATE TRIGGER record_scoreboard_update
  AFTER UPDATE OF home_score, away_score, status, note, outcome, player_of_match ON matches
  WHEN OLD.home_score <> NEW.home_score OR OLD.away_score <> NEW.away_score
    OR OLD.status <> NEW.status OR OLD.note <> NEW.note OR OLD.outcome IS NOT NEW.outcome
    OR OLD.player_of_match <> NEW.player_of_match
BEGIN
    INSERT INTO scoreboard_history(match_id,home_score,away_score,status,note,updated_at,outcome,player_of_match)
    VALUES(NEW.id,NEW.home_score,NEW.away_score,NEW.status,NEW.note,NEW.updated_at,NEW.outcome,NEW.player_of_match);
END;
