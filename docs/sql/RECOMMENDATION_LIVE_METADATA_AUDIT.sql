-- REC-01 aggregate metadata audit; no learner data or mutation.
-- PostgreSQL 16+ pg_input_is_valid protects malformed historical text envelopes.
WITH namespaces(namespace) AS (
  VALUES ('studydeck.catalog.v1.cefr'),
    ('studydeck.catalog.v1.grammar'),
    ('studydeck.catalog.v1.ielts_legacy'),
    ('studydeck.catalog.v1.ielts_open'),
    ('studydeck.catalog.v1.expanded_topic'),
    ('studydeck.catalog.v1.expanded_cefr')
), course_scope AS (
  SELECT c.id,c.topic AS namespace,c.review_status,c.catalog_access,
    CASE WHEN pg_input_is_valid(c.description,'jsonb') THEN c.description::jsonb END AS release_doc
  FROM public.courses c JOIN namespaces n ON n.namespace=c.topic
), units AS (
  SELECT c.namespace,c.review_status AS course_review,c.catalog_access AS course_access,
    c.release_doc->>'state' AS release_state,
    l.id,l.review_status,l.catalog_access,l.review_basis,
    CASE WHEN pg_input_is_valid(l.content,'jsonb') THEN l.content::jsonb END AS env
  FROM course_scope c JOIN public.lessons l ON l.course_id=c.id
), declared AS (
  SELECT u.*,
    CASE WHEN jsonb_typeof(env->'payload'->'durationMinutes')='number'
      THEN (env->'payload'->>'durationMinutes')::numeric END AS duration_minutes,
    CASE WHEN env->'payload'->>'level' IN ('A1','A2','B1','B2','C1','C2')
      THEN env->'payload'->>'level'
      WHEN w.total>0 AND w.cefr_count=w.total AND w.cefr_distinct=1 THEN w.single_level END AS declared_cefr,
    w.total AS payload_words,w.pending AS payload_pending_words
  FROM units u
  CROSS JOIN LATERAL (
    SELECT count(*) AS total,
      count(*) FILTER(WHERE value->>'review_status' IN ('pending','pending_review')) AS pending,
      count(*) FILTER(WHERE value->>'level' IN ('A1','A2','B1','B2','C1','C2')) AS cefr_count,
      count(DISTINCT value->>'level') AS cefr_distinct,min(value->>'level') AS single_level
    FROM jsonb_array_elements(CASE WHEN jsonb_typeof(u.env->'payload'->'words')='array'
      THEN u.env->'payload'->'words' ELSE '[]'::jsonb END)
  ) w
), catalog_rollup AS (
  SELECT namespace,
    count(*) AS units,
    count(*) FILTER(WHERE release_state='ready') AS release_ready,
    count(*) FILTER(WHERE release_state='pending_review') AS release_pending,
    count(*) FILTER(WHERE release_state IS DISTINCT FROM 'ready' AND release_state IS DISTINCT FROM 'pending_review') AS release_other_or_unknown,
    count(*) FILTER(WHERE review_status='approved') AS lesson_db_approved,
    count(*) FILTER(WHERE review_status='pending') AS lesson_db_pending,
    count(*) FILTER(WHERE review_status='rejected') AS lesson_db_rejected,
    count(*) FILTER(WHERE course_review='approved' AND review_status='approved') AS both_course_lesson_db_approved,
    count(*) FILTER(WHERE course_review<>'rejected' AND review_status<>'rejected'
      AND (course_review='approved' OR course_access='reference')
      AND (review_status='approved' OR catalog_access='reference')) AS reference_visible_by_catalog_flags,
    count(*) FILTER(WHERE env IS NULL OR jsonb_typeof(env->'payload') IS DISTINCT FROM 'object') AS malformed_or_missing_payload,
    count(*) FILTER(WHERE payload_pending_words>0) AS units_with_pending_source_words,
    sum(payload_words) AS payload_words,
    sum(payload_pending_words) AS pending_source_words,
    count(*) FILTER(WHERE declared_cefr IS NOT NULL) AS declared_cefr_units,
    count(*) FILTER(WHERE duration_minutes>0) AS declared_positive_duration_units,
    count(*) FILTER(WHERE duration_minutes>0 AND duration_minutes<=30) AS declared_units_le_30min,
    min(duration_minutes) FILTER(WHERE duration_minutes>0) AS min_declared_positive_minutes,
    max(duration_minutes) FILTER(WHERE duration_minutes>0) AS max_declared_positive_minutes,
    count(*) FILTER(WHERE jsonb_typeof(env->'payload'->'prerequisites')='array') AS declared_prereq_arrays
  FROM declared GROUP BY namespace
), word_rollup AS (
  SELECT u.namespace,count(*) AS linked_vocab_rows,
    count(*) FILTER(WHERE v.review_status='approved') AS linked_word_db_approved,
    count(*) FILTER(WHERE v.review_status='pending') AS linked_word_db_pending,
    count(*) FILTER(WHERE v.review_status='rejected') AS linked_word_db_rejected,
    count(*) FILTER(WHERE v.review_status='approved'
      AND v.review_basis='owner_cleaned_active_app_20261216_required6; not_independent_expert_review') AS owner_cleaned_approved_words
  FROM units u JOIN public.vocabulary v ON v.lesson_id=u.id
  GROUP BY u.namespace
)
SELECT n.namespace,
  coalesce((SELECT count(*) FROM course_scope c WHERE c.namespace=n.namespace),0) AS courses,
  to_jsonb(cr)-'namespace' AS metadata,to_jsonb(wr)-'namespace' AS vocab_review
FROM namespaces n LEFT JOIN catalog_rollup cr ON cr.namespace=n.namespace
LEFT JOIN word_rollup wr ON wr.namespace=n.namespace
ORDER BY n.namespace;
