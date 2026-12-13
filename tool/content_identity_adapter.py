"""Prototype request adapter for the private typed binding RPC; no DB transport."""
import re
from uuid import UUID


def binding(namespace, entity, external_id, internal_id, version, checksum):
    if not re.fullmatch(r'[a-z0-9][a-z0-9._-]{0,63}', namespace):
        raise ValueError('Invalid namespace')
    if not re.fullmatch(r'[a-z0-9][a-z0-9._:-]{0,127}', external_id):
        raise ValueError('Invalid external ID')
    if not re.fullmatch(r'[0-9]+\.[0-9]+\.[0-9]+', version) or not re.fullmatch(r'[0-9a-f]{64}', checksum):
        raise ValueError('Invalid revision')
    targets = [None, None, None, None]
    if entity == 'eduword':
        if type(internal_id) is not int or not -(2**31) <= internal_id < 2**31:
            raise ValueError('Expected legacy integer')
        targets[3] = internal_id
    elif entity in ('course', 'lesson', 'vocabulary'):
        if not isinstance(internal_id, str) or str(UUID(internal_id)) != internal_id:
            raise ValueError('Expected existing UUID')
        targets[('course', 'lesson', 'vocabulary').index(entity)] = internal_id
    else:
        raise ValueError('Unsupported entity')
    return ('select * from studydeck_private.bind_content_identity(%s,%s,%s,%s,%s,%s,%s,%s,%s)',
            (namespace, entity, external_id, version, checksum, *targets))
