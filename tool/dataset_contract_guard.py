"""Additional application-side RAG admission checks; no retrieval or embeddings.

Run AFTER the pinned dataset's structural/bundle validator. This guard does not
replace Dots' validator, schema approval, license review or runtime authorization.
"""


PRIVATE_FIELDS = {
    'correct_answer', 'answer_key', 'accepted_answers', 'answer_payload',
    'scoring_rules', 'private_rubric', 'transcript_evidence', 'answer_evidence',
}


def rag_errors(records, *, tag_ids, source_status, mode='fixture'):
    errors = []
    documents = {x['record']['document_id']: x['record'] for x in records
                 if x['schema'] == 'rag/knowledge_document'}
    licenses = {x['record']['license_id']: x['record'] for x in records
                if x['schema'] == 'governance/content_license'}

    def private(value):
        if isinstance(value, dict):
            return any(k.lower() in PRIVATE_FIELDS or private(v) for k, v in value.items())
        if isinstance(value, list):
            return any(private(v) for v in value)
        return value == 'SCORER_ONLY'

    for wrapped in records:
        if wrapped['schema'] not in ('rag/knowledge_document', 'rag/knowledge_chunk'):
            continue
        row = wrapped['record']
        metadata = row['metadata']
        key = metadata['external_id']
        if private(row):
            errors.append('RAG_PRIVATE_SCORING:' + key)
        for field in ('review_status', 'content_version', 'language', 'license_id'):
            if row[field] != metadata[field]:
                errors.append('RAG_METADATA_' + field.upper() + ':' + key)
        if row['topic'] not in tag_ids or row['topic'] not in row['knowledge_tags']:
            errors.append('RAG_TOPIC:' + key)
        if any(tag not in tag_ids for tag in row['knowledge_tags']):
            errors.append('RAG_KNOWLEDGE_TAG:' + key)
        if row['source_id'] not in metadata['source_ids'] or row['source_id'] not in source_status:
            errors.append('RAG_SOURCE:' + key)
        if row.get('source_id') == 'tid':
            errors.append('RAG_BLOCKED_SOURCE:' + key)
        if wrapped['schema'] == 'rag/knowledge_chunk':
            parent = documents.get(row['document_id'])
            if parent is None:
                errors.append('RAG_PARENT_MISSING:' + key)
            else:
                for field in ('content_version', 'source_id', 'source_url', 'license_id', 'language', 'review_status'):
                    if row[field] != parent[field]:
                        errors.append('RAG_PARENT_' + field.upper() + ':' + key)
                if row['status'] == 'ACTIVE' and parent['status'] != 'ACTIVE':
                    errors.append('RAG_PARENT_INACTIVE:' + key)
                if row['topic'] != parent['topic'] or not set(row['knowledge_tags']) <= set(parent['knowledge_tags']):
                    errors.append('RAG_PARENT_TAGS:' + key)
                if mode == 'production' and parent.get('rights_state') != 'ALLOWED':
                    errors.append('RAG_PARENT_RIGHTS:' + key)
        if mode == 'production':
            license_row = licenses.get(row['license_id'], {})
            if (row['status'] != 'ACTIVE' or row['review_status'] != 'APPROVED'
                    or not metadata['is_active']
                    or metadata['content_origin'] in ('SYNTHETIC_TEST', 'REFERENCE_ONLY')
                    or not metadata.get('review_evidence_id')
                    or row.get('rights_state', 'ALLOWED') != 'ALLOWED'
                    or source_status.get(row['source_id']) != 'APPROVED_SOURCE'
                    or license_row.get('decision') != 'ALLOWED'
                    or 'RAG' not in license_row.get('allowed_surfaces', [])
                    or license_row.get('revoked_at')):
                errors.append('RAG_RELEASE_GATE:' + key)
    return sorted(set(errors))
