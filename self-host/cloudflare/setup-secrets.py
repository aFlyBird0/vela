"""Prepare a private deployment secrets file outside the project."""
import getpass
import json
import os
from pathlib import Path
import secrets
import sys

if len(sys.argv) != 2:
    raise SystemExit("Usage: python3 setup-secrets.py /private/path/secrets.json")
destination = Path(sys.argv[1]).expanduser().resolve()
if destination.is_relative_to(Path(__file__).resolve().parent):
    raise SystemExit("Choose a private location outside the deployment directory.")
key_id = input("Cloudflare TURN key ID: ").strip()
token = getpass.getpass("Cloudflare TURN key API token: ").strip()
if not key_id or not token:
    raise SystemExit("Both TURN fields are required.")
destination.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
with os.fdopen(os.open(destination, os.O_CREAT | os.O_EXCL | os.O_WRONLY, 0o600), "w") as output:
    json.dump({"ENROLLMENT_SECRET": secrets.token_hex(32), "TURN_KEY_ID": key_id,
               "TURN_KEY_TOKEN": token}, output)
    output.write("\n")
