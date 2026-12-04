CREATE EXTENSION IF NOT EXISTS pgcrypto;

CREATE TABLE IF NOT EXISTS users (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  display_name VARCHAR(40) NOT NULL,
  username VARCHAR(24) UNIQUE,
  avatar_url TEXT,
  country_code CHAR(2) NOT NULL DEFAULT 'GH',
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS player_ratings (
  user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  time_control VARCHAR(16) NOT NULL CHECK (time_control IN ('bullet','blitz','rapid','classical')),
  rating INTEGER NOT NULL DEFAULT 1200 CHECK (rating BETWEEN 100 AND 4000),
  games_played INTEGER NOT NULL DEFAULT 0,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  PRIMARY KEY (user_id, time_control)
);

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
  time_control VARCHAR(16) NOT NULL DEFAULT 'rapid',
  result VARCHAR(8) NOT NULL DEFAULT '*',
  pgn TEXT,
  final_fen TEXT,
  started_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  finished_at TIMESTAMPTZ
);

CREATE INDEX IF NOT EXISTS games_started_at_idx ON games(started_at DESC);
CREATE INDEX IF NOT EXISTS ratings_leaderboard_idx ON player_ratings(time_control, rating DESC);
