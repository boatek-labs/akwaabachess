CREATE EXTENSION IF NOT EXISTS pgcrypto;

CREATE TABLE IF NOT EXISTS users (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  display_name VARCHAR(40) NOT NULL,
  username VARCHAR(24) UNIQUE,
  email VARCHAR(254) UNIQUE,
  google_sub VARCHAR(255) UNIQUE,
  avatar_url TEXT,
  country_code CHAR(2) NOT NULL DEFAULT 'GH',
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
ALTER TABLE users ADD COLUMN IF NOT EXISTS email VARCHAR(254);
ALTER TABLE users ADD COLUMN IF NOT EXISTS google_sub VARCHAR(255);
CREATE UNIQUE INDEX IF NOT EXISTS users_email_unique_idx ON users (LOWER(email)) WHERE email IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS users_google_sub_unique_idx ON users (google_sub);

CREATE TABLE IF NOT EXISTS player_ratings (
  user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  time_control VARCHAR(16) NOT NULL CHECK (time_control IN ('bullet','blitz','rapid','classical')),
  rating INTEGER NOT NULL DEFAULT 1200 CHECK (rating BETWEEN 100 AND 4000),
  games_played INTEGER NOT NULL DEFAULT 0,
  wins INTEGER NOT NULL DEFAULT 0,
  draws INTEGER NOT NULL DEFAULT 0,
  losses INTEGER NOT NULL DEFAULT 0,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  PRIMARY KEY (user_id, time_control)
);

ALTER TABLE player_ratings ADD COLUMN IF NOT EXISTS wins INTEGER NOT NULL DEFAULT 0;
ALTER TABLE player_ratings ADD COLUMN IF NOT EXISTS draws INTEGER NOT NULL DEFAULT 0;
ALTER TABLE player_ratings ADD COLUMN IF NOT EXISTS losses INTEGER NOT NULL DEFAULT 0;

CREATE TABLE IF NOT EXISTS schools (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name VARCHAR(120) NOT NULL,
  region VARCHAR(80),
  district VARCHAR(80),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE TABLE IF NOT EXISTS school_members (
  school_id UUID NOT NULL REFERENCES schools(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  role VARCHAR(16) NOT NULL DEFAULT 'player' CHECK (role IN ('player','coach','captain')),
  joined_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  PRIMARY KEY (school_id, user_id)
);

CREATE TABLE IF NOT EXISTS games (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  white_player UUID REFERENCES users(id),
  black_player UUID REFERENCES users(id),
  time_control VARCHAR(16) NOT NULL DEFAULT 'rapid' CHECK (time_control IN ('bullet','blitz','rapid','classical')),
  result VARCHAR(8) NOT NULL DEFAULT '*' CHECK (result IN ('*','1-0','0-1','1/2-1/2')),
  pgn TEXT,
  final_fen TEXT,
  started_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  finished_at TIMESTAMPTZ
);
CREATE INDEX IF NOT EXISTS games_started_at_idx ON games(started_at DESC);
CREATE INDEX IF NOT EXISTS ratings_leaderboard_idx ON player_ratings(time_control, rating DESC);

CREATE TABLE IF NOT EXISTS tournaments (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name VARCHAR(140) NOT NULL,
  description TEXT,
  format VARCHAR(16) NOT NULL CHECK (format IN ('swiss','round_robin','knockout')),
  time_control VARCHAR(16) NOT NULL DEFAULT 'rapid' CHECK (time_control IN ('bullet','blitz','rapid','classical')),
  status VARCHAR(16) NOT NULL DEFAULT 'draft' CHECK (status IN ('draft','registration','live','completed','cancelled')),
  starts_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE TABLE IF NOT EXISTS tournament_entries (
  tournament_id UUID NOT NULL REFERENCES tournaments(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  seed INTEGER,
  score NUMERIC(5,1) NOT NULL DEFAULT 0,
  registered_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  PRIMARY KEY (tournament_id, user_id)
);
CREATE TABLE IF NOT EXISTS tournament_rounds (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  tournament_id UUID NOT NULL REFERENCES tournaments(id) ON DELETE CASCADE,
  round_number INTEGER NOT NULL,
  white_player UUID REFERENCES users(id),
  black_player UUID REFERENCES users(id),
  game_id UUID REFERENCES games(id),
  result VARCHAR(8) NOT NULL DEFAULT '*',
  UNIQUE (tournament_id, round_number, white_player, black_player)
);


-- Social, moderation and tournament progression
CREATE TABLE IF NOT EXISTS friendships (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  requester_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  addressee_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  status VARCHAR(16) NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','accepted','declined','blocked')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  CHECK (requester_id <> addressee_id),
  UNIQUE (requester_id, addressee_id)
);
CREATE INDEX IF NOT EXISTS friendships_addressee_status_idx ON friendships(addressee_id,status);
CREATE TABLE IF NOT EXISTS player_blocks (
  blocker_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  blocked_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  PRIMARY KEY (blocker_id,blocked_id),
  CHECK (blocker_id <> blocked_id)
);
CREATE TABLE IF NOT EXISTS player_reports (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  reporter_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  reported_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  game_id UUID REFERENCES games(id) ON DELETE SET NULL,
  category VARCHAR(24) NOT NULL CHECK (category IN ('harassment','cheating','inappropriate_chat','impersonation','other')),
  details VARCHAR(1000),
  status VARCHAR(16) NOT NULL DEFAULT 'open' CHECK (status IN ('open','reviewing','resolved','dismissed')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  CHECK (reporter_id <> reported_id)
);
CREATE INDEX IF NOT EXISTS player_reports_status_idx ON player_reports(status,created_at DESC);
CREATE TABLE IF NOT EXISTS tournament_rounds (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  tournament_id UUID NOT NULL REFERENCES tournaments(id) ON DELETE CASCADE,
  round_number INTEGER NOT NULL,
  white_player UUID REFERENCES users(id),
  black_player UUID REFERENCES users(id),
  game_id UUID REFERENCES games(id),
  result VARCHAR(8) NOT NULL DEFAULT '*',
  UNIQUE (tournament_id, round_number, white_player, black_player)
);
CREATE INDEX IF NOT EXISTS tournament_rounds_tournament_round_idx ON tournament_rounds(tournament_id,round_number);
