-- Supporting indexes for tournament standings, pairing history and round progression.
CREATE INDEX IF NOT EXISTS tournament_rounds_tournament_round_idx
  ON tournament_rounds(tournament_id, round_number);
CREATE INDEX IF NOT EXISTS tournament_entries_score_idx
  ON tournament_entries(tournament_id, score DESC, seed NULLS LAST);
