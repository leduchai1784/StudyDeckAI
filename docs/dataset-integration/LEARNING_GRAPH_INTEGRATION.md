# Learning graph integration

Keep baseline graph and IDs unchanged. Independent checks: 1,483 nodes, 2,993 edges; ASSESSES 1,377, RELATED_TO 768, REMEDIATES 75, BUILDS_ON 423, REQUIRES 280, REVIEW_OF 70. Zero duplicate nodes/dangling edges; iterative topological unlock reaches all 350 lessons; hard-cycle set empty. [Evidence](evidence/independent-graph.json), [learning_graph/learning_graph.json:1](../../scratch/worktrees/dataset/studydeck-data/learning_graph/learning_graph.json#L1).

REQUIRES orientation is **dependent → prerequisite**. Only REQUIRES gates eligibility; BUILDS_ON is progression guidance, RELATED_TO semantic association, REVIEW_OF review candidate, REMEDIATES targeted recovery, ASSESSES assessment→objective evidence coverage. Do not reverse edge direction or gate on all soft edges. Check type pairs, graph revision and all objective coverage during import. Current DB has no graph/objective tables; generic learning_logs.reference_id UUID has no graph FK. Current grammar roadmap picks incomplete local content, not this graph.

Future typed node identity links, graph edges unique(version,from,to,relation), outgoing/reverse indexes, valid endpoint constraints, separate hard DAG validation at release time. Query missing prerequisites with NOT EXISTS a trusted passing progress/evidence record for each outgoing REQUIRES. Compare objective mastery to declared threshold (0–1), retain evidence version/as_of; absent evidence is unknown, never automatically mastered. Do not treat scheduled prerequisite or completed UI screen as passed.

| Query | Proposed rule |
|---|---|
| Eligible lessons | Published approved licensed ready body AND all required passes AND session/consent gates |
| Next lesson | Eligible set sorted by level/course unit order + goal/time; no synthetic rank claim |
| Missing prerequisites | Recursive REQUIRES closure minus trusted passed set, return IDs/reasons |
| Recommended review | Due reviews and REVIEW_OF links intersect published content |
| Weak tags | Owner-only evidence-based mastery below threshold, tagged content mapping |
| Remediation | REMEDIATES edges for weak objective/tag, followed by eligibility filtering |

Join curriculum outlines to approved content by stable lesson_id; all 350 outlines are DRAFT. Adapter may read baseline BLUEPRINT_ONLY as OUTLINE_ONLY but must not mutate baseline or serve outline as lesson. Live traversal/performance/mastery integration is not implemented; only dataset closed-world topology is verified.
