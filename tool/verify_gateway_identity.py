"""Opt-in real Supabase signature/claims acceptance; no database/provider calls.

Supply an existing learner access token via private process environment only.
Never pass a token as a CLI argument or send it to chat. Prints no token/user ID.
"""
import asyncio
import json
import os
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from backend.gateway import Rejected, Settings, Verifier  # noqa: E402


async def verify():
    token = os.environ.get('STUDYDECK_SECURITY_JWT', '')
    if not token:
        print('BLOCKED: supply STUDYDECK_SECURITY_JWT through private local environment; no token in chat/arguments')
        return 2
    if len(token) > 8192:
        print('FAIL: invalid token size; no value printed')
        return 1
    # Marker satisfies local Settings shape; this verifier never uses a provider.
    settings = Settings('https://sxrbxlsuuqidjrpgzxwb.supabase.co/auth/v1',
                        'local-identity-verification-only')
    verifier = Verifier(settings)
    try:
        await verifier.verify(token)
        print(json.dumps({'real_project_signature_and_claims_verified': True,
                          'provider_called': False, 'database_accessed': False,
                          'oauth_device_rls_acceptance_claimed': False}))
        return 0
    except Rejected as failure:
        print(json.dumps({'verified': False, 'status': failure.status, 'code': failure.code}))
        return 1
    except Exception:
        print('FAIL: identity verification unavailable; no raw error/token printed')
        return 1
    finally:
        await verifier.close()


if __name__ == '__main__':
    sys.exit(asyncio.run(verify()))
