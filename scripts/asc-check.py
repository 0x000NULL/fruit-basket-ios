#!/usr/bin/env python3
"""Checks the App Store Connect setup before a first upload (scripts/release.sh --check-only).

    ASC_KEY_ID=... ASC_ISSUER_ID=... [ASC_KEY_PATH=...] scripts/asc-check.py [bundle-id]

1. The .p8 exists and openssl can sign with it.
2. A JWT made from it is accepted by the App Store Connect API (so the key ID and issuer ID
   match and the key isn't revoked).
3. The key looks like an Admin key. Cloud signing needs Admin: an App Manager key archives fine
   but export fails with "You haven't been given access to cloud-managed distribution
   certificates". The probe reads Users and Access, which non-Admin keys can't. It warns rather
   than fails, because the role matrix isn't fully documented.
4. An app record exists for the bundle ID (default net.ethanaldrich.fruitbasket).

Only the Python standard library and the system openssl are used (ES256 via `openssl dgst`,
then DER -> raw r||s as JWT wants). Read-only: the API calls are GETs.
"""

import base64
import json
import os
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.request
from pathlib import Path

API = "https://api.appstoreconnect.apple.com/v1"


def b64url(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode()


def der_to_raw(der: bytes) -> bytes:
    """ECDSA DER signature (SEQUENCE { INTEGER r, INTEGER s }) -> 64-byte r||s."""
    if der[0] != 0x30:
        raise ValueError("not a DER sequence")
    i = 2 if der[1] < 0x80 else 2 + (der[1] & 0x7F)
    parts = []
    for _ in range(2):
        if der[i] != 0x02:
            raise ValueError("expected INTEGER")
        length = der[i + 1]
        value = der[i + 2:i + 2 + length].lstrip(b"\x00")
        parts.append(value.rjust(32, b"\x00"))
        i += 2 + length
    return parts[0] + parts[1]


def make_jwt(key_id: str, issuer: str, key_path: Path) -> str:
    now = int(time.time())
    header = b64url(json.dumps({"alg": "ES256", "kid": key_id, "typ": "JWT"}, separators=(",", ":")).encode())
    payload = b64url(json.dumps({"iss": issuer, "iat": now, "exp": now + 600, "aud": "appstoreconnect-v1"},
                                separators=(",", ":")).encode())
    signing_input = f"{header}.{payload}".encode()
    with tempfile.NamedTemporaryFile(delete=False) as f:
        f.write(signing_input)
        msg = f.name
    try:
        der = subprocess.run(["openssl", "dgst", "-sha256", "-sign", str(key_path), msg],
                             check=True, capture_output=True).stdout
    finally:
        os.unlink(msg)
    return f"{header}.{payload}.{b64url(der_to_raw(der))}"


def get(path: str, token: str) -> tuple[int, dict]:
    req = urllib.request.Request(f"{API}{path}", headers={"Authorization": f"Bearer {token}"})
    try:
        with urllib.request.urlopen(req, timeout=30) as resp:
            return resp.status, json.load(resp)
    except urllib.error.HTTPError as e:
        try:
            body = json.load(e)
        except Exception:
            body = {}
        return e.code, body


def main() -> int:
    bundle_id = sys.argv[1] if len(sys.argv) > 1 else "net.ethanaldrich.fruitbasket"
    print("note  cloud signing (release.sh export) needs an API key with the Admin role")
    key_id = os.environ.get("ASC_KEY_ID", "")
    issuer = os.environ.get("ASC_ISSUER_ID", "")
    if not key_id or not issuer:
        print("FAIL  ASC_KEY_ID and ASC_ISSUER_ID must be set (docs/RELEASING.md step 4)")
        return 1
    key_path = Path(os.environ.get("ASC_KEY_PATH") or Path.home() / ".appstoreconnect/private_keys" / f"AuthKey_{key_id}.p8")
    if not key_path.is_file():
        print(f"FAIL  no API key at {key_path}")
        return 1
    print(f"ok    API key file {key_path}")

    try:
        token = make_jwt(key_id, issuer, key_path)
    except (subprocess.CalledProcessError, ValueError) as e:
        print(f"FAIL  couldn't sign with the key ({e}); is it the .p8 from App Store Connect?")
        return 1

    status, body = get(f"/apps?filter[bundleId]={bundle_id}&fields[apps]=name,bundleId,sku", token)
    if status == 401:
        print("FAIL  App Store Connect rejected the key: check ASC_KEY_ID / ASC_ISSUER_ID, or the key was revoked")
        return 1
    if status == 403:
        print("FAIL  the key works but can't read apps; create an Admin key")
        return 1
    if status != 200:
        errors = "; ".join(e.get("detail", "") for e in body.get("errors", []))
        print(f"FAIL  App Store Connect API returned {status} {errors}")
        return 1
    print(f"ok    API key accepted (key {key_id})")

    # Role probe: Users and Access is readable with an Admin key, not with App Manager.
    role_status, _ = get("/users?limit=1", token)
    if role_status == 200:
        print("ok    key can read Users and Access: Admin-level, enough for cloud signing")
    elif role_status == 403:
        print("WARN  key can't read Users and Access: probably not Admin. Export will fail with"
              " 'cloud-managed distribution certificates'; create an Admin key (docs/RELEASING.md step 3)")
    else:
        print(f"WARN  couldn't determine the key's role (Users and Access returned {role_status})")

    apps = body.get("data", [])
    if not apps:
        print(f"FAIL  no app record for {bundle_id}: create it in App Store Connect › Apps (docs/RELEASING.md step 2)")
        return 1
    attrs = apps[0].get("attributes", {})
    print(f"ok    app record: {attrs.get('name')} ({attrs.get('bundleId')}, SKU {attrs.get('sku')})")
    return 0


if __name__ == "__main__":
    sys.exit(main())
