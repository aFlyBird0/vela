-- Version 1. Credentials are represented only by their SHA-256 digests.
CREATE TABLE IF NOT EXISTS registration (
    id INTEGER PRIMARY KEY CHECK (id = 1),
    host TEXT NOT NULL,
    viewer TEXT NOT NULL
);
