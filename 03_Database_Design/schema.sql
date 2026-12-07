-- Purpose: define the five relational tables, constraints and experimental indexes.
-- build.py selects a fresh staging database before executing this file.
-- In Workbench, select an empty database first.

CREATE TABLE STORIES (
    story_id BIGINT PRIMARY KEY,
    title TEXT NOT NULL,
    author VARCHAR(255),
    created_at DATETIME,
    score INT,
    reported_comment_count INT,
    url TEXT,
    availability VARCHAR(16) NOT NULL,
    context_only BOOLEAN NOT NULL
);

CREATE TABLE COMMENTS (
    comment_id BIGINT PRIMARY KEY,
    story_id BIGINT NOT NULL,
    parent_comment_id BIGINT,
    source_parent_id BIGINT,
    body MEDIUMTEXT NOT NULL,
    author VARCHAR(255),
    created_at DATETIME,
    availability VARCHAR(16) NOT NULL,
    context_only BOOLEAN NOT NULL,
    -- Keep the baseline explicit: a later composite index can replace an implicit FK index.
    INDEX story_id (story_id),
    FOREIGN KEY (story_id) REFERENCES STORIES (story_id),
    FOREIGN KEY (parent_comment_id) REFERENCES COMMENTS (comment_id)
);

CREATE TABLE TERMS (
    term_id INT UNSIGNED PRIMARY KEY,
    normalized_text VARCHAR(160) NOT NULL,
    term_type VARCHAR(12) NOT NULL,
    displayable BOOLEAN NOT NULL,
    UNIQUE (normalized_text, term_type)
);

CREATE TABLE STORY_TERMS (
    story_id BIGINT NOT NULL,
    term_id INT UNSIGNED NOT NULL,
    occurrence_count INT NOT NULL,
    PRIMARY KEY (story_id, term_id),
    FOREIGN KEY (story_id) REFERENCES STORIES (story_id),
    FOREIGN KEY (term_id) REFERENCES TERMS (term_id)
);

CREATE TABLE COMMENT_TERMS (
    comment_id BIGINT NOT NULL,
    term_id INT UNSIGNED NOT NULL,
    occurrence_count INT NOT NULL,
    PRIMARY KEY (comment_id, term_id),
    FOREIGN KEY (comment_id) REFERENCES COMMENTS (comment_id),
    FOREIGN KEY (term_id) REFERENCES TERMS (term_id)
);

-- Candidate designs stay invisible to normal application queries.
-- Experiments enable them for their own connection and inspect the actual plan.
CREATE INDEX ix_experiment_created ON COMMENTS (created_at) INVISIBLE;
CREATE INDEX ix_experiment_context_created ON COMMENTS (context_only, created_at) INVISIBLE;
-- Support the actual thread query's equality filter followed by chronological order.
CREATE INDEX ix_experiment_story_created ON COMMENTS (story_id, created_at, comment_id) INVISIBLE;
