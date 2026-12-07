"""Short-lived setup codes for a Mac or an iPhone in the existing conversation."""
from __future__ import annotations

import argparse
import hashlib
import json
import secrets
import time
import uuid
from pathlib import Path
from urllib.parse import urlparse

from .provision import private_json
from .store import ServiceError, Settings, Store

PREFIX = "smbr_enroll_"


def table(db):
    db.execute("""CREATE TABLE IF NOT EXISTS enrollments (
        code_hash TEXT PRIMARY KEY, device_id TEXT UNIQUE NOT NULL,
        expires_at REAL NOT NULL, credential TEXT NOT NULL)""")


def create_code(store: Store, export: dict, ttl: int = 900, now: float | None = None) -> str:
    token = export.get("token")
    if not isinstance(token, str):
        raise ValueError("Invalid device export")
    device = store.authenticate("Bearer " + token)
    identity = store.identity(device)
    if any(export.get(key) != identity[key] for key in ("deviceID", "peerID", "pairID")):
        raise ValueError("Device export does not match this deployment")
    credential = {**identity, "token": token}
    return _save_code(store, device, credential, export.get("baseURL", ""), ttl, now)


def create_phone_code(store: Store, account: str, origin: str, ttl: int = 900, now: float | None = None,
                      *, replace: bool = False) -> str:
    account = " ".join(account.split()).casefold()
    matching = [key for key in store.devices if account and account in (key, store.account_name(key).casefold())]
    if len(matching) != 1:
        raise ValueError("Choose one existing account by name or UUID")
    device = matching[0]
    credential = {**store.identity(device), "phone": True, "replace": replace}
    return _save_code(store, "phone:" + device, credential, origin, ttl, now)


def _save_code(store: Store, slot: str, credential: dict, origin: str, ttl: int, now: float | None) -> str:
    if not 60 <= ttl <= 3600:
        raise ValueError("Setup lifetime must be between 60 and 3600 seconds")
    parsed = urlparse(origin)
    if parsed.scheme != "https" or not parsed.hostname or parsed.username or parsed.password or parsed.query or parsed.fragment or parsed.path not in ("", "/"):
        raise ValueError("Setup requires a public HTTPS origin")
    credential = {**credential, "baseURL": origin.rstrip("/")}
    code = PREFIX + secrets.token_urlsafe(32)
    current = time.time() if now is None else now
    with store.connect() as db:
        db.execute("BEGIN IMMEDIATE")
        table(db)
        if credential.get("phone") and not credential["replace"] and db.execute(
            "SELECT 1 FROM phone_installations WHERE account_id=?", (credential["deviceID"],)
        ).fetchone():
            raise ValueError("This account already has an iPhone. Use --replace-phone to replace it.")
        db.execute("DELETE FROM enrollments WHERE expires_at<=? OR device_id=?", (current, slot))
        db.execute("INSERT INTO enrollments VALUES (?,?,?,?)",
                   (hashlib.sha256(code.encode()).hexdigest(), slot, current + ttl, json.dumps(credential)))
    return code


def redeem_code(store: Store, authorization: str | None, now: float | None = None) -> dict:
    prefix = "Bearer " + PREFIX
    if not authorization or not authorization.startswith(prefix) or len(authorization) != len(prefix) + 43:
        raise ServiceError(401, "Setup code is invalid, expired, or already used")
    digest = hashlib.sha256(authorization[7:].encode()).hexdigest()
    current = time.time() if now is None else now
    result = None
    with store.connect() as db:
        db.execute("BEGIN IMMEDIATE")
        table(db)
        db.execute("DELETE FROM enrollments WHERE expires_at<=?", (current,))
        row = db.execute("SELECT credential FROM enrollments WHERE code_hash=?", (digest,)).fetchone()
        if row:
            result = json.loads(row["credential"])
            if result.pop("phone", False):
                account = result["deviceID"]
                if account not in store.devices:
                    raise ServiceError(401, "The account for this setup code is unavailable")
                if result.pop("replace", False):
                    db.execute("DELETE FROM phone_installations WHERE account_id=?", (account,))
                elif db.execute("SELECT 1 FROM phone_installations WHERE account_id=?", (account,)).fetchone():
                    raise ServiceError(409, "This account already has an iPhone")
                token = secrets.token_urlsafe(48)
                db.execute("INSERT INTO phone_installations VALUES (?,?,?)",
                           (str(uuid.uuid4()), account, hashlib.sha256(token.encode()).hexdigest()))
                result["token"] = token
            db.execute("DELETE FROM enrollments WHERE code_hash=?", (digest,))
    if result is None:
        raise ServiceError(401, "Setup code is invalid, expired, or already used")
    # Revalidate credentials against the current conversation.
    store.authenticate("Bearer " + result["token"])
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    target = parser.add_mutually_exclusive_group(required=True)
    target.add_argument("--device-file", type=Path)
    target.add_argument("--mobile-for", metavar="NAME_OR_UUID", help="Account that the iPhone will use")
    parser.add_argument("--replace-phone", action="store_true", help="Revoke the current phone when this code is redeemed")
    parser.add_argument("--base-url", required=True)
    parser.add_argument("--output", required=True, type=Path, help="New private JSON file for the setup code")
    parser.add_argument("--ttl", type=int, default=900)
    args = parser.parse_args()
    if args.replace_phone and args.mobile_for is None:
        parser.error("--replace-phone requires --mobile-for")
    if args.output.exists():
        parser.error("Output already exists; choose a new path")
    try:
        store = Store(Settings.from_environment())
        if args.mobile_for is not None:
            code = create_phone_code(store, args.mobile_for, args.base_url, args.ttl, replace=args.replace_phone)
        else:
            export = json.loads(args.device_file.expanduser().read_text())
            export["baseURL"] = args.base_url
            code = create_code(store, export, args.ttl)
        private_json(args.output, {"server": args.base_url, "setupCode": code, "expiresInSeconds": args.ttl})
    except (OSError, ValueError, ServiceError) as error:
        parser.error(str(error))
    print(f"Saved private one-use setup code to {args.output}. Existing identities and message history are unchanged.")


if __name__ == "__main__":
    main()
