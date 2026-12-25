-- Daily totals only: a report is added to these rows and then forgotten.
-- bucket is the upper bound in ms for timings, -1 for plain counts.
CREATE TABLE IF NOT EXISTS stats (
  day TEXT NOT NULL,
  platform TEXT NOT NULL,
  version TEXT NOT NULL,
  name TEXT NOT NULL,
  bucket INTEGER NOT NULL,
  n INTEGER NOT NULL,
  PRIMARY KEY (day, platform, version, name, bucket)
) WITHOUT ROWID;
