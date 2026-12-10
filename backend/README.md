# SUNYA Backend

Run from this directory:
```sh
python -m pip install -r requirements.txt
uvicorn app.main:app --host 127.0.0.1 --port 8000
```
Both main:app and app.main:app now resolve to the same API.
Configure GOOGLE_WEB_CLIENT_ID and provider API keys on the server. Send a current Google ID token as Authorization: Bearer <token> for records and AI. SUNYA_BETA_SUBJECTS is a comma-separated list of verified Google subject IDs for private beta access only. Paid checkout remains disabled pending server-side verification. External AI providers require keys and may incur charges.
The records_v2 table isolates records by verified subject. Legacy records are intentionally retained but not exposed; migrate them only after verifying ownership. Do not delete the old database.
Production still requires TLS, rate limiting, database migrations, secure backups, verified billing and device testing. Do not deploy publicly until these are completed.
Run tests with PYTHONPATH=. pytest -q.
