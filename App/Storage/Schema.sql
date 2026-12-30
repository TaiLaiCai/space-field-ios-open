-- Fresh databases only, executed in a transaction. Never replace an existing schema.
CREATE TABLE homes (
    id        TEXT PRIMARY KEY,
    name      TEXT NOT NULL CHECK (length(trim(name, ' ' || char(9, 10, 13, 12288))) > 0),
    layout    TEXT NOT NULL,
    heading   REAL CHECK (heading BETWEEN 0 AND 360),
    is_sample INTEGER NOT NULL CHECK (is_sample IN (0, 1))
) STRICT;

CREATE UNIQUE INDEX one_sample ON homes(is_sample) WHERE is_sample = 1;

CREATE TABLE spots (
    id      TEXT PRIMARY KEY,
    home_id TEXT NOT NULL REFERENCES homes(id) ON DELETE CASCADE,
    kind    TEXT NOT NULL CHECK (kind IN ('door', 'window', 'room')),
    name    TEXT NOT NULL CHECK (length(trim(name, ' ' || char(9, 10, 13, 12288))) > 0),
    sector  INTEGER CHECK (sector BETWEEN 0 AND 8),
    -- NULL = unobserved, 0 = checked and absent, 1 = observed.
    light   INTEGER CHECK (light IN (0, 1)),
    air     INTEGER CHECK (air IN (0, 1)),
    path    INTEGER CHECK (path IN (0, 1)),
    damp    INTEGER CHECK (damp IN (0, 1)),
    note    TEXT NOT NULL
) STRICT;
CREATE INDEX spots_by_home ON spots(home_id);

CREATE TRIGGER preserve_source BEFORE UPDATE OF is_sample ON homes
WHEN NEW.is_sample <> OLD.is_sample
BEGIN
    SELECT RAISE(ABORT, 'source changed');
END;

CREATE TRIGGER preserve_owner BEFORE UPDATE OF home_id ON spots
WHEN NEW.home_id <> OLD.home_id
BEGIN
    SELECT RAISE(ABORT, 'owner changed');
END;

-- Store only completed actions. A newly observed problem always starts unchecked.
CREATE TABLE completions (
    spot_id TEXT NOT NULL REFERENCES spots(id) ON DELETE CASCADE,
    issue   TEXT NOT NULL,
    PRIMARY KEY (spot_id, issue)
) STRICT;

CREATE VIEW active_issues(spot_id, issue) AS
    SELECT id, 'light' FROM spots WHERE light = 1 UNION ALL
    SELECT id, 'air'   FROM spots WHERE air = 1 UNION ALL
    SELECT id, 'path'  FROM spots WHERE path = 1 UNION ALL
    SELECT id, 'damp'  FROM spots WHERE damp = 1;

CREATE TRIGGER require_observation BEFORE INSERT ON completions
WHEN NOT EXISTS (SELECT 1 FROM active_issues WHERE spot_id = NEW.spot_id AND issue = NEW.issue)
BEGIN
    SELECT RAISE(ABORT, 'no matching observation');
END;

CREATE TRIGGER immutable_completion BEFORE UPDATE ON completions
BEGIN
    SELECT RAISE(ABORT, 'remove and recheck instead');
END;

CREATE TRIGGER clear_stale_completions AFTER UPDATE OF light, air, path, damp ON spots
BEGIN
    DELETE FROM completions WHERE spot_id = NEW.id
        AND issue NOT IN (SELECT issue FROM active_issues WHERE spot_id = NEW.id);
END;

PRAGMA user_version = 1;
