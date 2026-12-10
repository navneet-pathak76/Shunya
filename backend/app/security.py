"""Authentication and fail-closed access control for the SUNYA API."""
import os
from fastapi import Depends, HTTPException
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from google.auth.transport import requests
from google.oauth2 import id_token

bearer = HTTPBearer(auto_error=False)

def verify_google_token(token: str) -> dict:
    audience = os.getenv("GOOGLE_WEB_CLIENT_ID", "").strip()
    if not audience:
        raise HTTPException(503, "Google authentication is not configured")
    if not token:
        raise HTTPException(401, "Google ID token required")
    try:
        claims = id_token.verify_oauth2_token(token, requests.Request(), audience)
        if not claims.get("sub"):
            raise ValueError("Missing subject")
        return claims
    except Exception as exc:
        raise HTTPException(401, "Invalid or expired Google ID token") from exc

def current_user(credentials: HTTPAuthorizationCredentials | None = Depends(bearer)) -> str:
    if credentials is None:
        raise HTTPException(401, "Authentication required")
    return str(verify_google_token(credentials.credentials)["sub"])

def require_sunya_access(user: str = Depends(current_user)) -> str:
    # Private beta only. Never trust a client-side purchase or trial flag.
    allowed = {v.strip() for v in os.getenv("SUNYA_BETA_SUBJECTS", "").split(",") if v.strip()}
    if user not in allowed:
        raise HTTPException(403, "SUNYA AI access has not been enabled for this account")
    return user
