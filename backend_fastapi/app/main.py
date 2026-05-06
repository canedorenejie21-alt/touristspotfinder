from __future__ import annotations

import base64
import json
import os
import re
from dataclasses import dataclass
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any
from uuid import uuid4
from urllib.parse import urlencode

import jwt
from dotenv import load_dotenv
from fastapi import FastAPI, Header, HTTPException, Query
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse, RedirectResponse, HTMLResponse
from fastapi.staticfiles import StaticFiles
from pydantic import BaseModel, ConfigDict, Field
from passlib.context import CryptContext
from passlib.context import CryptContext

try:
    import firebase_admin
    from firebase_admin import credentials, firestore, storage
except Exception:  # pragma: no cover - optional until credentials exist
    firebase_admin = None
    credentials = None
    firestore = None
    storage = None

BASE_DIR = Path(__file__).resolve().parent.parent
load_dotenv(BASE_DIR / ".env")


class Settings(BaseModel):
    api_host: str = os.getenv("API_HOST", "0.0.0.0")
    api_port: int = int(os.getenv("API_PORT", "8000"))
    # CORS - comma-separated list or * for all
    frontend_origins: list[str] = [item.strip() for item in os.getenv("FRONTEND_ORIGINS", "*").split(",") if item.strip()]
    # Production-specific frontend origins (takes precedence over frontend_origins when NODE_ENV=production)
    production_origins: list[str] = [item.strip() for item in os.getenv("PRODUCTION_ORIGINS", "").split(",") if item.strip()]
    jwt_secret: str = os.getenv("JWT_SECRET", "change-me")
    use_firebase: bool = os.getenv("USE_FIREBASE", "false").lower() == "true"
    firebase_credentials_path: str = os.getenv("FIREBASE_CREDENTIALS_PATH", "")
    firebase_storage_bucket: str = os.getenv("FIREBASE_STORAGE_BUCKET", "")
    data_file: Path = (BASE_DIR / os.getenv("DATA_FILE", "data/db.json")).resolve()
    upload_dir: Path = (BASE_DIR / os.getenv("UPLOAD_DIR", "uploads")).resolve()
    # OAuth settings
    google_client_id: str = os.getenv("GOOGLE_CLIENT_ID", "")
    google_client_secret: str = os.getenv("GOOGLE_CLIENT_SECRET", "")
    facebook_app_id: str = os.getenv("FACEBOOK_APP_ID", "")
    facebook_app_secret: str = os.getenv("FACEBOOK_APP_SECRET", "")
    # OAuth redirect URIs - can be comma-separated list
    oauth_redirect_uri: str = os.getenv("OAUTH_REDIRECT_URI", "http://localhost:8000/api/auth/callback.html")
    allowed_oauth_redirects: list[str] = [item.strip() for item in os.getenv("ALLOWED_OAUTH_REDIRECTS", "").split(",") if item.strip()]
    # Production HTTPS URLs (if different from localhost)
    production_oauth_redirect_uri: str = os.getenv("PRODUCTION_OAUTH_REDIRECT_URI", "")
    production_allowed_redirects: list[str] = [item.strip() for item in os.getenv("PRODUCTION_ALLOWED_REDIRECTS", "").split(",") if item.strip()]
    # Environment
    node_env: str = os.getenv("NODE_ENV", "development")


settings = Settings()

# Password hashing context
pwd_context = CryptContext(schemes=["bcrypt"], deprecated="auto")

# Helper to get appropriate CORS origins based on environment
def get_cors_origins() -> list[str]:
    if settings.node_env == "production" and settings.production_origins:
        return settings.production_origins
    if settings.frontend_origins == ["*"]:
        return ["*"]
    return settings.frontend_origins

# Helper to get OAuth redirect URI based on environment
def get_oauth_redirect_uri() -> str:
    if settings.node_env == "production" and settings.production_oauth_redirect_uri:
        return settings.production_oauth_redirect_uri
    return settings.oauth_redirect_uri

# Helper to get allowed OAuth redirects based on environment
def get_allowed_oauth_redirects() -> list[str]:
    if settings.node_env == "production" and settings.production_allowed_redirects:
        return settings.production_allowed_redirects
    # Fallback to allowed_oauth_redirects or use redirect_uri as single allowed
    return settings.allowed_oauth_redirects or [settings.oauth_redirect_uri]
settings.upload_dir.mkdir(parents=True, exist_ok=True)
settings.data_file.parent.mkdir(parents=True, exist_ok=True)


ALLOWED_REGIONS = {"Luzon", "Visayas", "Mindanao"}
MIME_TO_EXTENSION = {
    "image/jpeg": ".jpg",
    "image/jpg": ".jpg",
    "image/png": ".png",
    "image/webp": ".webp",
}


def iso_now() -> str:
    return datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")


def parse_iso(value: str | None) -> datetime:
    if not value:
        return datetime.fromtimestamp(0, tz=timezone.utc)
    return datetime.fromisoformat(value.replace("Z", "+00:00"))


def sanitize_text(value: Any, max_length: int = 120) -> str:
    return re.sub(r"\s+", " ", str(value or "")).strip()[:max_length]


def normalize_region(value: str | None) -> str:
    return value if value in ALLOWED_REGIONS else "All"


def ensure_data_shape(raw_data: dict[str, Any]) -> dict[str, list[dict[str, Any]]]:
    return {
        "locations": list(raw_data.get("locations") or []),
        "visits": list(raw_data.get("visits") or []),
        "feedback": list(raw_data.get("feedback") or []),
        "comments": list(raw_data.get("comments") or []),
        "users": list(raw_data.get("users") or []),
        "sessions": list(raw_data.get("sessions") or []),
        "photos": list(raw_data.get("photos") or []),
    }


def hash_password(password: str) -> str:
    """Hash a password using bcrypt."""
    # Truncate to 72 bytes for bcrypt compatibility
    return pwd_context.hash(password[:72])


def verify_password(plain_password: str, hashed_password: str) -> bool:
    """Verify a password against its hash."""
    return pwd_context.verify(plain_password[:72], hashed_password)


def is_valid_email(email: str) -> tuple[bool, str]:
    """
    Validate email format and check against disposable email domains.
    Returns (is_valid, error_message).
    """
    # Basic email regex
    email_regex = r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$'
    if not re.match(email_regex, email):
        return False, "Invalid email format."
    
    # Check for disposable email domains (common ones)
    disposable_domains = {
        '10minutemail.com', 'tempmail.com', 'guerrillamail.com', 'mailinator.com',
        'fakeinbox.com', 'trashmail.com', 'disposable.com', 'throwaway.com',
        'temp-mail.org', 'sharklasers.com', 'getairmail.com', 'tempmail.net',
        'maildrop.cc', 'dispostable.com', 'mailnull.com', '0-mail.com'
    }
    
    domain = email.split('@')[-1].lower()
    if domain in disposable_domains:
        return False, "Disposable email addresses are not allowed. Please use a real email."
    
    # Check for common typo domains (optional)
    real_domains = {'gmail.com', 'yahoo.com', 'hotmail.com', 'outlook.com', 'icloud.com', 'protonmail.com'}
    # You could add more validation here if needed
    
    return True, ""


def get_next_id(items: list[dict[str, Any]]) -> int:
    return max((int(item.get("id", 0)) for item in items), default=0) + 1


def create_initials(display_name: str) -> str:
    parts = [part for part in sanitize_text(display_name, 60).split(" ") if part][:2]
    return ("".join(part[0] for part in parts) or "TG").upper()


def sanitize_user(user: dict[str, Any] | None) -> dict[str, Any] | None:
    if not user:
        return None
    return {
        "id": user.get("id"),
        "displayName": user.get("displayName"),
        "email": user.get("email"),
        "provider": user.get("provider"),
        "initials": user.get("initials"),
        "createdAt": user.get("createdAt"),
    }


def haversine_km(lat1: float, lng1: float, lat2: float, lng2: float) -> float:
    import math

    to_radians = lambda value: (value * math.pi) / 180
    earth_radius_km = 6371
    d_lat = to_radians(lat2 - lat1)
    d_lng = to_radians(lng2 - lng1)
    a = (
        math.sin(d_lat / 2) ** 2
        + math.cos(to_radians(lat1))
        * math.cos(to_radians(lat2))
        * math.sin(d_lng / 2) ** 2
    )
    return 2 * earth_radius_km * math.atan2(math.sqrt(a), math.sqrt(1 - a))


def build_recommendations(data: dict[str, list[dict[str, Any]]]) -> list[dict[str, Any]]:
    feedback_by_location: dict[int, list[int]] = {}
    visits_by_location: dict[int, int] = {}

    for item in data["feedback"]:
        location_id = item.get("locationId")
        if location_id is None:
            continue
        feedback_by_location.setdefault(int(location_id), []).append(int(item.get("rating", 0)))

    for visit in data["visits"]:
        location_id = visit.get("locationId")
        if location_id is None:
            continue
        visits_by_location[int(location_id)] = visits_by_location.get(int(location_id), 0) + 1

    results: list[dict[str, Any]] = []
    for location in data["locations"]:
        ratings = feedback_by_location.get(int(location["id"]), [])
        visit_count = visits_by_location.get(int(location["id"]), 0)
        average_rating = sum(ratings) / len(ratings) if ratings else 0
        score = visit_count * 1.4 + average_rating * 2
        results.append(
            {
                **location,
                "visitCount": visit_count,
                "averageRating": round(average_rating, 1),
                "score": round(score, 2),
            }
        )

    return sorted(results, key=lambda item: (-item["score"], -item["averageRating"]))[:5]


def build_analytics(data: dict[str, list[dict[str, Any]]]) -> dict[str, Any]:
    location_map = {int(location["id"]): location for location in data["locations"]}
    visits_by_region = {"Luzon": 0, "Visayas": 0, "Mindanao": 0}
    ratings_breakdown = {"1": 0, "2": 0, "3": 0, "4": 0, "5": 0}
    all_ratings: list[int] = []

    for visit in data["visits"]:
        location = location_map.get(int(visit.get("locationId"))) if visit.get("locationId") is not None else None
        region = location.get("region") if location else "All"
        if region in visits_by_region:
            visits_by_region[region] += 1

    for item in data["feedback"]:
        rating = int(item.get("rating", 0))
        if 1 <= rating <= 5:
            ratings_breakdown[str(rating)] += 1
            all_ratings.append(rating)

    average_rating = round(sum(all_ratings) / len(all_ratings), 1) if all_ratings else 0.0

    return {
        "totals": {
            "locations": len(data["locations"]),
            "pins": len(data["visits"]),
            "photos": len(data["photos"]),
            "users": len(data["users"]),
            "averageRating": average_rating,
        },
        "visitsByRegion": visits_by_region,
        "ratingsBreakdown": ratings_breakdown,
    }


def build_photo_feed(data: dict[str, list[dict[str, Any]]]) -> list[dict[str, Any]]:
    location_map = {int(location["id"]): location for location in data["locations"]}
    user_map = {int(user["id"]): user for user in data["users"]}
    feed: list[dict[str, Any]] = []
    for photo in sorted(data["photos"], key=lambda item: parse_iso(item.get("createdAt")), reverse=True):
        location = location_map.get(int(photo["locationId"])) if photo.get("locationId") is not None else None
        user = user_map.get(int(photo["userId"])) if photo.get("userId") is not None else None
        feed.append(
            {
                **photo,
                "locationName": location.get("name") if location else "Unknown destination",
                "uploaderName": user.get("displayName") if user else "Traveler",
            }
        )
    return feed


class LocalRepository:
    def __init__(self, data_file: Path, upload_dir: Path) -> None:
        self.data_file = data_file
        self.upload_dir = upload_dir
        if not self.data_file.exists():
            self.write_data(ensure_data_shape({}))

    def read_data(self) -> dict[str, list[dict[str, Any]]]:
        return ensure_data_shape(json.loads(self.data_file.read_text(encoding="utf-8")))

    def write_data(self, data: dict[str, list[dict[str, Any]]]) -> None:
        self.data_file.write_text(f"{json.dumps(ensure_data_shape(data), indent=2)}\n", encoding="utf-8")

    def upload_photo(self, image_bytes: bytes, content_type: str, file_name: str) -> str:
        extension = Path(file_name).suffix.lower() or MIME_TO_EXTENSION.get(content_type, ".jpg")
        safe_name = f"{uuid4().hex}{extension}"
        target = self.upload_dir / safe_name
        target.write_bytes(image_bytes)
        return f"/uploads/{safe_name}"


class FirebaseRepository:
    collection_names = ("locations", "visits", "feedback", "comments", "users", "photos")

    def __init__(self, credentials_path: str, storage_bucket: str) -> None:
        if firebase_admin is None:
            raise RuntimeError("firebase-admin is not installed.")

        app = firebase_admin.get_app() if firebase_admin._apps else firebase_admin.initialize_app(
            credentials.Certificate(credentials_path),
            {"storageBucket": storage_bucket} if storage_bucket else None,
        )
        self.db = firestore.client(app=app)
        self.bucket = storage.bucket(app=app) if storage_bucket else None

    def read_data(self) -> dict[str, list[dict[str, Any]]]:
        payload = ensure_data_shape({})
        for collection in self.collection_names:
            documents = [doc.to_dict() for doc in self.db.collection(collection).stream()]
            payload[collection] = documents
        return payload

    def write_collection(self, name: str, items: list[dict[str, Any]]) -> None:
        collection = self.db.collection(name)
        existing = [doc.id for doc in collection.stream()]
        batch = self.db.batch()
        for doc_id in existing:
            batch.delete(collection.document(doc_id))
        for item in items:
            batch.set(collection.document(str(item["id"])), item)
        batch.commit()

    def write_data(self, data: dict[str, list[dict[str, Any]]]) -> None:
        for collection in self.collection_names:
            self.write_collection(collection, data[collection])

    def upload_photo(self, image_bytes: bytes, content_type: str, file_name: str) -> str:
        if self.bucket is None:
            raise RuntimeError("FIREBASE_STORAGE_BUCKET is required for photo uploads.")
        extension = Path(file_name).suffix.lower() or MIME_TO_EXTENSION.get(content_type, ".jpg")
        blob = self.bucket.blob(f"tourism-photos/{uuid4().hex}{extension}")
        blob.upload_from_string(image_bytes, content_type=content_type)
        return blob.generate_signed_url(version="v4", expiration=timedelta(days=7), method="GET")


# OAuth state store (use Redis in production)
# Format: {state: {"provider": str, "redirect_uri": str, "created_at": str, "nonce": str}}
oauth_states: dict[str, dict[str, Any]] = {}


def generate_state_and_nonce() -> tuple[str, str]:
    state = uuid4().hex
    nonce = uuid4().hex
    return state, nonce


def is_state_valid(state_data: dict[str, Any], max_age_minutes: int = 10) -> bool:
    created = datetime.fromisoformat(state_data.get("created_at", ""))
    if datetime.now(created.tzinfo) - created > timedelta(minutes=max_age_minutes):
        return False
    return True


def get_google_auth_url(state: str, nonce: str, redirect_uri: str) -> str:
    client_id = settings.google_client_id
    if not client_id:
        raise HTTPException(status_code=503, detail="Google OAuth not configured. Set GOOGLE_CLIENT_ID in .env")
    params = {
        "client_id": client_id,
        "redirect_uri": redirect_uri,
        "response_type": "code",
        "scope": "openid email profile",
        "access_type": "offline",
        "state": state,
        "nonce": nonce,
        "prompt": "select_account"
    }
    return f"https://accounts.google.com/o/oauth2/v2/auth?{urlencode(params)}"


def get_facebook_auth_url(state: str, redirect_uri: str) -> str:
    app_id = settings.facebook_app_id
    if not app_id:
        raise HTTPException(status_code=503, detail="Facebook OAuth not configured. Set FACEBOOK_APP_ID in .env")
    params = {
        "client_id": app_id,
        "redirect_uri": redirect_uri,
        "response_type": "code",
        "scope": "email,public_profile",
        "state": state
    }
    return f"https://www.facebook.com/v18.0/dialog/oauth?{urlencode(params)}"


async def exchange_google_code(code: str, nonce: str | None = None) -> dict[str, Any]:
    import httpx
    from google.oauth2 import id_token
    from google.auth.transport import requests

    client_id = settings.google_client_id
    client_secret = settings.google_client_secret
    redirect_uri = settings.oauth_redirect_uri

    async with httpx.AsyncClient() as client:
        resp = await client.post(
            "https://oauth2.googleapis.com/token",
            data={
                "client_id": client_id,
                "client_secret": client_secret,
                "code": code,
                "grant_type": "authorization_code",
                "redirect_uri": redirect_uri
            }
        )
        if resp.status_code != 200:
            raise HTTPException(status_code=400, detail="Failed to exchange Google authorization code")
        token_data = resp.json()
        id_token_str = token_data.get("id_token")
        if not id_token_str:
            raise HTTPException(status_code=400, detail="No ID token received from Google")

        # Verify ID token signature and claims
        try:
            request_adapter = requests.Request()
            payload = id_token.verify_oauth2_token(id_token_str, request_adapter, client_id)
        except ValueError as exc:
            raise HTTPException(status_code=401, detail=f"Invalid ID token: {str(exc)}") from exc

        # Verify nonce if provided
        if nonce and payload.get("nonce") != nonce:
            raise HTTPException(status_code=401, detail="Invalid nonce")

        return {
            "email": payload.get("email", "").lower(),
            "displayName": payload.get("name", ""),
            "provider": "google",
            "picture": payload.get("picture"),
            "oauth_id": payload.get("sub")  # Google's unique user ID
        }


async def exchange_facebook_code(code: str) -> dict[str, Any]:
    import httpx
    app_id = settings.facebook_app_id
    app_secret = settings.facebook_app_secret
    redirect_uri = settings.oauth_redirect_uri

    async with httpx.AsyncClient() as client:
        # Exchange code for short-lived access token
        resp = await client.get(
            "https://graph.facebook.com/v18.0/oauth/access_token",
            params={
                "client_id": app_id,
                "client_secret": app_secret,
                "redirect_uri": redirect_uri,
                "code": code
            }
        )
        if resp.status_code != 200:
            raise HTTPException(status_code=400, detail="Failed to exchange Facebook authorization code")
        token_data = resp.json()
        access_token = token_data.get("access_token")

        # Verify token with debug_token
        debug_resp = await client.get(
            "https://graph.facebook.com/debug_token",
            params={
                "input_token": access_token,
                "access_token": f"{app_id}|{app_secret}"
            }
        )
        if debug_resp.status_code != 200:
            raise HTTPException(status_code=401, detail="Failed to verify Facebook token")
        debug_data = debug_resp.json().get("data", {})
        if not debug_data.get("is_valid"):
            raise HTTPException(status_code=401, detail="Invalid Facebook token")

        # Get user info
        resp2 = await client.get(
            "https://graph.facebook.com/v18.0/me",
            params={
                "fields": "id,name,email,picture",
                "access_token": access_token
            }
        )
        if resp2.status_code != 200:
            raise HTTPException(status_code=400, detail="Failed to fetch Facebook user info")
        user_data = resp2.json()
        return {
            "email": (user_data.get("email") or f"{user_data.get('id')}@facebook.com").lower(),
            "displayName": user_data.get("name", ""),
            "provider": "facebook",
            "picture": user_data.get("picture", {}).get("data", {}).get("url"),
            "oauth_id": user_data.get("id")  # Facebook's user ID
        }


repository = LocalRepository(settings.data_file, settings.upload_dir) if not (settings.use_firebase and settings.firebase_credentials_path) else FirebaseRepository(settings.firebase_credentials_path, settings.firebase_storage_bucket)


# ============ AUTH REQUEST MODELS ============

class ManualLoginRequest(BaseModel):
    """Login with email and password (manual registration users)."""
    email: str
    password: str


class RegisterRequest(BaseModel):
    """Register a new manual user with email and password."""
    displayName: str
    email: str
    password: str


class SocialLoginRequest(BaseModel):
    """Legacy social-style login (demo mode - no real OAuth)."""
    provider: str
    displayName: str
    email: str


class OAuthCallbackRequest(BaseModel):
    """Request from OAuth callback with user info from provider."""
    provider: str
    email: str
    displayName: str
    picture: str | None = None
    oauth_id: str | None = None  # Provider's user ID (for linking)


# ============ AUTH HELPERS ============

def find_user_by_email(data: dict[str, list[dict[str, Any]]], email: str) -> dict[str, Any] | None:
    """Find a user by email (case-insensitive) across all providers."""
    email_lower = email.lower()
    return next((item for item in data["users"] if item.get("email", "").lower() == email_lower), None)


def find_user_by_oauth_id(data: dict[str, list[dict[str, Any]]], provider: str, oauth_id: str) -> dict[str, Any] | None:
    """Find a user by OAuth provider ID."""
    return next((item for item in data["users"]
                 if item.get("provider") == provider and item.get("oauth_id") == oauth_id), None)


def authenticate_manual_user(data: dict[str, list[dict[str, Any]]], email: str, password: str) -> dict[str, Any] | None:
    """Authenticate a manual user with email and password."""
    user = find_user_by_email(data, email)
    if not user:
        return None
    # Only manual users have password_hash
    password_hash = user.get("password_hash")
    if not password_hash:
        return None  # This is a social-only account
    if verify_password(password, password_hash):
        return user
    return None


def create_or_link_user(
    data: dict[str, list[dict[str, Any]]],
    provider: str,
    email: str,
    displayName: str,
    picture: str | None = None,
    oauth_id: str | None = None,
    password: str | None = None
) -> tuple[dict[str, Any], bool]:
    """
    Create a new user or link to existing account by email.
    Returns (user, was_created).
    """
    email_lower = email.lower()
    
    # Check if user exists with this email (any provider)
    existing_user = find_user_by_email(data, email_lower)
    
    if existing_user:
        # Existing user - update info and optionally link OAuth
        user = existing_user  # modify in place
        user["displayName"] = displayName
        user["lastLoginAt"] = iso_now()
        if picture and not user.get("picture"):
            user["picture"] = picture
        # If this OAuth provider isn't already linked, link it
        if provider not in ["manual", user.get("provider")]:
            # This shouldn't normally happen - would need multi-provider field
            # For now, just update provider to the new one
            user["provider"] = provider
        was_created = False
    else:
        # New user - create record
        user = {
            "id": get_next_id(data["users"]),
            "displayName": displayName,
            "email": email_lower,
            "provider": provider,
            "initials": create_initials(displayName),
            "createdAt": iso_now(),
            "lastLoginAt": iso_now(),
            "picture": picture,
        }
        if password:
            user["password_hash"] = hash_password(password)
        if oauth_id:
            user["oauth_id"] = oauth_id
        data["users"].append(user)
        was_created = True

    return user, was_created


class LoginRequest(BaseModel):
    provider: str
    displayName: str
    email: str


class VisitRequest(BaseModel):
    note: str = ""
    latitude: float
    longitude: float
    locationId: int | None = None
    customPlaceName: str = ""


class FeedbackRequest(BaseModel):
    locationId: int | None = None
    rating: int
    message: str


class CommentRequest(BaseModel):
    comment: str


class PhotoRequest(BaseModel):
    locationId: int
    caption: str = ""
    imageData: str
    fileName: str


class TourismResponseModel(BaseModel):
    model_config = ConfigDict(populate_by_name=True)


@dataclass
class SessionContext:
    user: dict[str, Any] | None
    token: str | None


def issue_token(user: dict[str, Any]) -> str:
    return jwt.encode(
        {
            "sub": str(user["id"]),
            "provider": user["provider"],
            "email": user["email"],
            "exp": datetime.now(timezone.utc) + timedelta(days=30),
        },
        settings.jwt_secret,
        algorithm="HS256",
    )


def get_session_context(authorization: str | None, data: dict[str, list[dict[str, Any]]]) -> SessionContext:
    if not authorization or not authorization.lower().startswith("bearer "):
        return SessionContext(user=None, token=None)

    token = authorization.split(" ", 1)[1].strip()
    try:
        payload = jwt.decode(token, settings.jwt_secret, algorithms=["HS256"])
    except jwt.PyJWTError:
        return SessionContext(user=None, token=None)

    user_id = int(payload.get("sub", 0))
    user = next((item for item in data["users"] if int(item.get("id", 0)) == user_id), None)
    return SessionContext(user=user, token=token if user else None)


def require_auth(authorization: str | None, data: dict[str, list[dict[str, Any]]]) -> dict[str, Any]:
    session = get_session_context(authorization, data)
    if not session.user:
        raise HTTPException(status_code=401, detail="Please sign in first.")
    return session.user


def decode_data_url(image_data: str) -> tuple[bytes, str]:
    match = re.match(r"^data:(image\/[a-zA-Z0-9.+-]+);base64,(.+)$", image_data)
    if not match:
        raise HTTPException(status_code=400, detail="Invalid image payload.")
    mime_type, payload = match.groups()
    if mime_type not in MIME_TO_EXTENSION:
        raise HTTPException(status_code=400, detail="Only PNG, JPEG, and WEBP images are supported.")
    try:
        return base64.b64decode(payload), mime_type
    except ValueError as exc:
        raise HTTPException(status_code=400, detail="Invalid base64 image data.") from exc


def build_location_feed(data: dict[str, list[dict[str, Any]]], region: str | None) -> list[dict[str, Any]]:
    if region and region != "All":
        return [location for location in data["locations"] if location.get("region") == region]
    return data["locations"]


app = FastAPI(title="Tourism Guide PH API", version="2.0.0")

# Add HTTPS enforcement middleware for production
@app.middleware("http")
async def enforce_https_middleware(request, call_next):
    if settings.node_env == "production" and not request.url.scheme == "https":
        # Allow health checks and internal traffic
        if not request.url.path.startswith("/api/health"):
            return JSONResponse(
                status_code=403,
                content={"error": "HTTPS required. Please use https:// in production."}
            )
    response = await call_next(request)
    return response

app.add_middleware(
    CORSMiddleware,
    allow_origins=get_cors_origins(),
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
    expose_headers=["*"]
)
app.mount("/uploads", StaticFiles(directory=str(settings.upload_dir)), name="uploads")


@app.get("/api/auth/callback.html")
async def oauth_callback_page() -> HTMLResponse:
    """Serve the OAuth callback HTML page."""
    callback_html = """
<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>Signing in...</title>
  <style>
    body {
      font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, Oxygen, Ubuntu, sans-serif;
      display: flex;
      justify-content: center;
      align-items: center;
      min-height: 100vh;
      margin: 0;
      background: #f5f5f5;
    }
    .card {
      background: white;
      padding: 2rem;
      border-radius: 12px;
      box-shadow: 0 4px 12px rgba(0,0,0,0.1);
      text-align: center;
    }
    h1 { color: #0d5b67; margin-bottom: 1rem; }
    p { color: #666; }
    .spinner {
      width: 40px;
      height: 40px;
      margin: 20px auto;
      border: 4px solid #e0e0e0;
      border-top-color: #0d5b67;
      border-radius: 50%;
      animation: spin 1s linear infinite;
    }
    @keyframes spin {
      to { transform: rotate(360deg); }
    }
  </style>
</head>
<body>
  <div class="card">
    <h1>Completing sign-in</h1>
    <div class="spinner"></div>
    <p>Please wait while we verify your credentials...</p>
  </div>

  <script>
    (async () => {
      const params = new URLSearchParams(window.location.search);
      const code = params.get("code");
      const state = params.get("state");
      const error = params.get("error");
      const errorDescription = params.get("error_description");

      if (error) {
        window.opener.postMessage({
          type: "oauth-error",
          error: errorDescription || error
        }, window.location.origin);
        window.close();
        return;
      }

      if (!code || !state) {
        window.opener.postMessage({
          type: "oauth-error",
          error: "Missing authorization code or state"
        }, window.location.origin);
        window.close();
        return;
      }

      try {
        const response = await fetch(`/api/auth/callback?code=${encodeURIComponent(code)}&state=${encodeURIComponent(state)}`);
        const data = await response.json();

        if (!response.ok) {
          throw new Error(data.error || "Authentication failed");
        }

        window.opener.postMessage({
          type: "oauth-complete",
          token: data.accessToken,
          user: data.user
        }, window.location.origin);

        document.querySelector("h1").textContent = "Signed in successfully!";
        document.querySelector("p").textContent = "You can close this window and return to the app.";
        document.querySelector(".spinner").style.borderTopColor = "#4CAF50";

        setTimeout(() => window.close(), 1500);
      } catch (err) {
        window.opener.postMessage({
          type: "oauth-error",
          error: err.message
        }, window.location.origin);
        document.querySelector("h1").textContent = "Sign-in failed";
        document.querySelector("p").textContent = err.message;
        document.querySelector(".spinner").style.borderTopColor = "#f44336";
        setTimeout(() => window.close(), 3000);
      }
    })();
  </script>
</body>
</html>"""
    return HTMLResponse(content=callback_html)


@app.get("/api/health")
def health() -> dict[str, str]:
    return {"status": "ok", "date": iso_now()}


@app.get("/api/session")
def session(authorization: str | None = Header(default=None)) -> dict[str, Any]:
    data = repository.read_data()
    context = get_session_context(authorization, data)
    return {"authenticated": bool(context.user), "user": sanitize_user(context.user)}


@app.get("/api/auth/{provider}")
async def oauth_login(provider: str, redirect_uri: str | None = None) -> RedirectResponse:
    """Initiate OAuth 2.0 flow for Google or Facebook."""
    state, nonce = generate_state_and_nonce()
    # Use production or development redirect URI based on environment
    effective_redirect_uri = redirect_uri or get_oauth_redirect_uri()
    
    # Validate redirect_uri (prevent open redirect attacks)
    allowed_redirects = get_allowed_oauth_redirects()
    if effective_redirect_uri not in allowed_redirects:
        raise HTTPException(status_code=400, detail="Redirect URI not allowed")

    oauth_states[state] = {
        "provider": provider,
        "redirect_uri": effective_redirect_uri,
        "created_at": iso_now(),
        "nonce": nonce
    }

    if provider == "google":
        auth_url = get_google_auth_url(state, nonce, effective_redirect_uri)
    elif provider == "facebook":
        auth_url = get_facebook_auth_url(state, effective_redirect_uri)
    else:
        raise HTTPException(status_code=400, detail="Provider must be google or facebook.")

    return RedirectResponse(auth_url)


@app.get("/api/auth/callback")
async def oauth_callback(
    code: str = Query(...),
    state: str = Query(...)
) -> dict[str, Any]:
    """Handle OAuth callback and exchange code for user info."""
    state_data = oauth_states.pop(state, None)
    if not state_data:
        raise HTTPException(status_code=400, detail="Invalid or expired OAuth state")

    # Check state expiration (10 minutes)
    if not is_state_valid(state_data, max_age_minutes=10):
        raise HTTPException(status_code=400, detail="OAuth state expired")

    provider = state_data["provider"]
    nonce = state_data.get("nonce")

    try:
        if provider == "google":
            user_info = await exchange_google_code(code, nonce)
        elif provider == "facebook":
            user_info = await exchange_facebook_code(code)
        else:
            raise HTTPException(status_code=400, detail="Invalid provider")
    except HTTPException:
        raise
    except Exception as exc:
        raise HTTPException(status_code=500, detail=f"OAuth exchange failed: {str(exc)}") from exc

    data = repository.read_data()
    email = user_info["email"]
    display_name = user_info["displayName"]
    oauth_id = user_info.get("oauth_id")
    picture = user_info.get("picture")

    if not display_name or not email or "@" not in email:
        raise HTTPException(status_code=400, detail="Incomplete user info from OAuth provider")

    # Create new user or link to existing by email
    user, was_created = create_or_link_user(
        data=data,
        provider=provider,
        email=email,
        displayName=display_name,
        picture=picture,
        oauth_id=oauth_id
    )

    # If linking to existing user (was_created=False), ensure we preserve provider appropriately
    # For linking, we might want to keep original provider or update? create_or_link_user updates provider to new.
    # That's okay - user can log in with either method.

    repository.write_data(data)
    token = issue_token(user)

    return {
        "authenticated": True,
        "user": sanitize_user(user),
        "accessToken": token
    }


@app.post("/api/auth/register")
def register(payload: RegisterRequest) -> dict[str, Any]:
    """Register a new user with email and password (manual registration)."""
    email = sanitize_text(payload.email, 120).lower()
    display_name = sanitize_text(payload.displayName, 60)
    password = payload.password

    # Validate email
    is_valid, error_msg = is_valid_email(email)
    if not is_valid:
        raise HTTPException(status_code=400, detail=error_msg)

    if not password or len(password) < 6:
        raise HTTPException(status_code=400, detail="Password must be at least 6 characters.")

    data = repository.read_data()

    # Check if user already exists with this email
    existing = find_user_by_email(data, email)
    if existing:
        raise HTTPException(status_code=400, detail="Email already registered. Please log in instead.")

    # Create new manual user
    user = {
        "id": get_next_id(data["users"]),
        "displayName": display_name,
        "email": email,
        "provider": "manual",
        "initials": create_initials(display_name),
        "password_hash": hash_password(password),
        "createdAt": iso_now(),
        "lastLoginAt": iso_now(),
    }

    data["users"].append(user)
    repository.write_data(data)
    token = issue_token(user)

    return {
        "authenticated": True,
        "user": sanitize_user(user),
        "accessToken": token
    }


@app.post("/api/auth/login-manual")
def login_manual(payload: ManualLoginRequest) -> dict[str, Any]:
    """Login with email and password (manual registration users)."""
    email = sanitize_text(payload.email, 120).lower()
    password = payload.password

    # Validate email format
    is_valid, error_msg = is_valid_email(email)
    if not is_valid:
        raise HTTPException(status_code=400, detail=error_msg)

    data = repository.read_data()
    user = authenticate_manual_user(data, email, password)

    if not user:
        raise HTTPException(status_code=401, detail="Invalid email or password.")

    # Update last login
    user["lastLoginAt"] = iso_now()
    repository.write_data(data)

    token = issue_token(user)
    return {
        "authenticated": True,
        "user": sanitize_user(user),
        "accessToken": token
    }


@app.post("/api/auth/login")
def login(payload: SocialLoginRequest) -> dict[str, Any]:
    """
    Legacy social-style login (demo mode) - accepts provider, displayName, email.
    Also supports account linking if email already exists.
    """
    provider = sanitize_text(payload.provider, 20).lower()
    display_name = sanitize_text(payload.displayName, 60)
    email = sanitize_text(payload.email, 120).lower()

    if provider not in {"google", "facebook"}:
        raise HTTPException(status_code=400, detail="Provider must be google or facebook.")
    if not display_name or "@" not in email:
        raise HTTPException(status_code=400, detail="Display name and valid email are required.")

    data = repository.read_data()

    # Look for existing user by email (any provider) to allow linking
    user = find_user_by_email(data, email)

    if user:
        # Linking: update to this provider (so they can log in with it)
        user["provider"] = provider
        user["displayName"] = display_name
        user["initials"] = create_initials(display_name)
        user["lastLoginAt"] = iso_now()
    else:
        # New user
        user = {
            "id": get_next_id(data["users"]),
            "displayName": display_name,
            "email": email,
            "provider": provider,
            "initials": create_initials(display_name),
            "createdAt": iso_now(),
            "lastLoginAt": iso_now(),
        }
        data["users"].append(user)

    repository.write_data(data)
    token = issue_token(user)

    return {
        "authenticated": True,
        "user": sanitize_user(user),
        "accessToken": token
    }


@app.post("/api/auth/logout")
def logout() -> dict[str, bool]:
    return {"authenticated": False}


@app.get("/api/locations")
def locations(region: str | None = None) -> list[dict[str, Any]]:
    data = repository.read_data()
    return build_location_feed(data, region)


@app.get("/api/visits")
def visits() -> list[dict[str, Any]]:
    data = repository.read_data()
    return data["visits"]


@app.post("/api/visits", status_code=201)
def create_visit(payload: VisitRequest, authorization: str | None = Header(default=None)) -> dict[str, Any]:
    data = repository.read_data()
    user = require_auth(authorization, data)
    note = sanitize_text(payload.note, 180)
    custom_place_name = sanitize_text(payload.customPlaceName, 80)

    visit = {
        "id": get_next_id(data["visits"]),
        "userId": user["id"],
        "visitorName": user["displayName"],
        "note": note,
        "latitude": payload.latitude,
        "longitude": payload.longitude,
        "locationId": payload.locationId,
        "customPlaceName": custom_place_name,
        "createdAt": iso_now(),
    }
    data["visits"].insert(0, visit)
    repository.write_data(data)
    return visit


@app.get("/api/feedback")
def feedback() -> list[dict[str, Any]]:
    data = repository.read_data()
    location_map = {int(location["id"]): location for location in data["locations"]}
    output = []
    for item in sorted(data["feedback"], key=lambda entry: parse_iso(entry.get("createdAt")), reverse=True):
        output.append(
            {
                **item,
                "locationName": location_map.get(int(item["locationId"]), {}).get("name", "General feedback")
                if item.get("locationId") is not None
                else "General feedback",
            }
        )
    return output


@app.post("/api/feedback", status_code=201)
def create_feedback(payload: FeedbackRequest, authorization: str | None = Header(default=None)) -> dict[str, Any]:
    data = repository.read_data()
    user = require_auth(authorization, data)
    if payload.rating < 1 or payload.rating > 5:
        raise HTTPException(status_code=400, detail="Rating must be between 1 and 5.")
    message = sanitize_text(payload.message, 220)
    if not message:
        raise HTTPException(status_code=400, detail="Feedback message is required.")

    item = {
        "id": get_next_id(data["feedback"]),
        "userId": user["id"],
        "name": user["displayName"],
        "message": message,
        "rating": payload.rating,
        "locationId": payload.locationId,
        "createdAt": iso_now(),
    }
    data["feedback"].insert(0, item)
    repository.write_data(data)
    return item


@app.get("/api/comments")
def comments() -> list[dict[str, Any]]:
    data = repository.read_data()
    return sorted(data["comments"], key=lambda entry: parse_iso(entry.get("createdAt")), reverse=True)


@app.post("/api/comments", status_code=201)
def create_comment(payload: CommentRequest, authorization: str | None = Header(default=None)) -> dict[str, Any]:
    data = repository.read_data()
    user = require_auth(authorization, data)
    comment = sanitize_text(payload.comment, 220)
    if not comment:
        raise HTTPException(status_code=400, detail="Comment is required.")

    item = {
        "id": get_next_id(data["comments"]),
        "userId": user["id"],
        "name": user["displayName"],
        "provider": user["provider"],
        "comment": comment,
        "createdAt": iso_now(),
    }
    data["comments"].insert(0, item)
    repository.write_data(data)
    return item


@app.get("/api/photos")
def photos() -> list[dict[str, Any]]:
    data = repository.read_data()
    return build_photo_feed(data)


@app.post("/api/photos", status_code=201)
def create_photo(payload: PhotoRequest, authorization: str | None = Header(default=None)) -> dict[str, Any]:
    data = repository.read_data()
    user = require_auth(authorization, data)
    if not any(int(location["id"]) == payload.locationId for location in data["locations"]):
        raise HTTPException(status_code=400, detail="Selected location does not exist.")

    image_bytes, mime_type = decode_data_url(payload.imageData)
    caption = sanitize_text(payload.caption, 180)
    photo_url = repository.upload_photo(image_bytes, mime_type, payload.fileName)

    item = {
        "id": get_next_id(data["photos"]),
        "userId": user["id"],
        "locationId": payload.locationId,
        "caption": caption,
        "url": photo_url,
        "createdAt": iso_now(),
    }
    data["photos"].insert(0, item)
    repository.write_data(data)
    return item


@app.get("/api/recommendations")
def recommendations() -> list[dict[str, Any]]:
    data = repository.read_data()
    return build_recommendations(data)


@app.get("/api/analytics")
def analytics() -> dict[str, Any]:
    data = repository.read_data()
    return build_analytics(data)


@app.get("/api/nearest")
def nearest(lat: float, lng: float) -> dict[str, Any]:
    data = repository.read_data()
    if not data["locations"]:
        raise HTTPException(status_code=404, detail="No locations found.")
    nearest_location = min(
        data["locations"],
        key=lambda location: haversine_km(lat, lng, float(location["latitude"]), float(location["longitude"])),
    )
    distance = haversine_km(lat, lng, float(nearest_location["latitude"]), float(nearest_location["longitude"]))
    return {**nearest_location, "distanceKm": round(distance, 2)}


@app.get("/api/summary")
def summary(region: str | None = None) -> dict[str, Any]:
    data = repository.read_data()
    return {
        "analytics": build_analytics(data),
        "recommendations": build_recommendations(data),
        "regions": ["All", "Luzon", "Visayas", "Mindanao"],
        "currentRegion": normalize_region(region),
    }


@app.exception_handler(HTTPException)
async def http_exception_handler(_, exc: HTTPException) -> JSONResponse:
    return JSONResponse(status_code=exc.status_code, content={"error": exc.detail})


@app.exception_handler(Exception)
async def unhandled_exception_handler(_, exc: Exception) -> JSONResponse:
    return JSONResponse(status_code=500, content={"error": str(exc) or "Unexpected server error."})


# Mount frontend static files as fallback (after all routes)
project_root = BASE_DIR.parent
frontend_public_dir = project_root / "public"
if frontend_public_dir.exists():
    app.mount("/", StaticFiles(directory=str(frontend_public_dir), html=True), name="frontend")
