from __future__ import annotations

import base64
import json
import os
import re
from dataclasses import dataclass
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any

import jwt
from dotenv import load_dotenv
from fastapi import FastAPI, Header, HTTPException
from fastapi.exceptions import RequestValidationError
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse
from fastapi.staticfiles import StaticFiles
from pydantic import BaseModel, ConfigDict, Field
from passlib.context import CryptContext

BASE_DIR = Path(__file__).resolve().parent.parent
load_dotenv(BASE_DIR / ".env")

from .repositories import SqlAlchemyRepository  # noqa: E402
from .schemas import CommentUpdateRequest, FeedbackUpdateRequest, LocationUpdateRequest, VisitUpdateRequest  # noqa: E402


class Settings(BaseModel):
    api_host: str = os.getenv("API_HOST", "0.0.0.0")
    api_port: int = int(os.getenv("API_PORT", "8000"))
    # CORS - comma-separated list or * for all
    frontend_origins: list[str] = [item.strip() for item in os.getenv("FRONTEND_ORIGINS", "*").split(",") if item.strip()]
    # Production-specific frontend origins (takes precedence over frontend_origins when NODE_ENV=production)
    production_origins: list[str] = [item.strip() for item in os.getenv("PRODUCTION_ORIGINS", "").split(",") if item.strip()]
    jwt_secret: str = os.getenv("JWT_SECRET", "change-me")
    data_file: Path = (BASE_DIR / os.getenv("DATA_FILE", "data/db.json")).resolve()
    upload_dir: Path = (BASE_DIR / os.getenv("UPLOAD_DIR", "uploads")).resolve()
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


repository = SqlAlchemyRepository(settings.data_file, settings.upload_dir)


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


# ============ AUTH HELPERS ============

def find_user_by_email(data: dict[str, list[dict[str, Any]]], email: str) -> dict[str, Any] | None:
    """Find a user by email (case-insensitive) across all providers."""
    email_lower = email.lower()
    return next((item for item in data["users"] if item.get("email", "").lower() == email_lower), None)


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


@app.get("/api/health")
def health() -> dict[str, Any]:
    database = repository.health() if hasattr(repository, "health") else {"database": "external"}
    return {"status": "ok", "date": iso_now(), **database}


@app.get("/api/session")
def session(authorization: str | None = Header(default=None)) -> dict[str, Any]:
    data = repository.read_data()
    context = get_session_context(authorization, data)
    return {"authenticated": bool(context.user), "user": sanitize_user(context.user)}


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


@app.post("/api/auth/logout")
def logout() -> dict[str, bool]:
    return {"authenticated": False}


@app.get("/api/locations")
def locations(region: str | None = None) -> list[dict[str, Any]]:
    data = repository.read_data()
    return build_location_feed(data, region)


@app.get("/api/locations/{location_id}")
def location_detail(location_id: int) -> dict[str, Any]:
    data = repository.read_data()
    location = next((item for item in data["locations"] if int(item.get("id", 0)) == location_id), None)
    if not location:
        raise HTTPException(status_code=404, detail="Location not found.")
    return location


@app.put("/api/locations/{location_id}")
def update_location(location_id: int, payload: LocationUpdateRequest) -> dict[str, Any]:
    updates = {key: value for key, value in payload.model_dump(exclude_unset=True).items()}
    if not updates:
        raise HTTPException(status_code=400, detail="No location updates provided.")
    if "region" in updates and updates["region"] not in ALLOWED_REGIONS:
        raise HTTPException(status_code=400, detail="Region must be Luzon, Visayas, or Mindanao.")

    if hasattr(repository, "update_item"):
        updated = repository.update_item("locations", location_id, updates)
        if not updated:
            raise HTTPException(status_code=404, detail="Location not found.")
        return updated

    data = repository.read_data()
    location = next((item for item in data["locations"] if int(item.get("id", 0)) == location_id), None)
    if not location:
        raise HTTPException(status_code=404, detail="Location not found.")
    location.update(updates)
    repository.write_data(data)
    return location


@app.delete("/api/locations/{location_id}")
def delete_location(location_id: int) -> dict[str, Any]:
    if hasattr(repository, "delete_item"):
        deleted = repository.delete_item("locations", location_id)
    else:
        data = repository.read_data()
        before = len(data["locations"])
        data["locations"] = [item for item in data["locations"] if int(item.get("id", 0)) != location_id]
        deleted = len(data["locations"]) < before
        if deleted:
            repository.write_data(data)
    if not deleted:
        raise HTTPException(status_code=404, detail="Location not found.")
    return {"deleted": True, "id": location_id}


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


@app.put("/api/visits/{visit_id}")
def update_visit(visit_id: int, payload: VisitUpdateRequest, authorization: str | None = Header(default=None)) -> dict[str, Any]:
    data = repository.read_data()
    require_auth(authorization, data)
    updates = {key: value for key, value in payload.model_dump(exclude_unset=True).items()}
    if not updates:
        raise HTTPException(status_code=400, detail="No visit updates provided.")
    if "note" in updates:
        updates["note"] = sanitize_text(updates["note"], 180)
    if "customPlaceName" in updates:
        updates["customPlaceName"] = sanitize_text(updates["customPlaceName"], 80)

    if hasattr(repository, "update_item"):
        updated = repository.update_item("visits", visit_id, updates)
        if not updated:
            raise HTTPException(status_code=404, detail="Visit not found.")
        return updated

    visit = next((item for item in data["visits"] if int(item.get("id", 0)) == visit_id), None)
    if not visit:
        raise HTTPException(status_code=404, detail="Visit not found.")
    visit.update(updates)
    repository.write_data(data)
    return visit


@app.delete("/api/visits/{visit_id}")
def delete_visit(visit_id: int, authorization: str | None = Header(default=None)) -> dict[str, Any]:
    data = repository.read_data()
    require_auth(authorization, data)
    if hasattr(repository, "delete_item"):
        deleted = repository.delete_item("visits", visit_id)
    else:
        before = len(data["visits"])
        data["visits"] = [item for item in data["visits"] if int(item.get("id", 0)) != visit_id]
        deleted = len(data["visits"]) < before
        if deleted:
            repository.write_data(data)
    if not deleted:
        raise HTTPException(status_code=404, detail="Visit not found.")
    return {"deleted": True, "id": visit_id}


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


@app.put("/api/feedback/{feedback_id}")
def update_feedback(feedback_id: int, payload: FeedbackUpdateRequest, authorization: str | None = Header(default=None)) -> dict[str, Any]:
    data = repository.read_data()
    require_auth(authorization, data)
    updates = {key: value for key, value in payload.model_dump(exclude_unset=True).items()}
    if not updates:
        raise HTTPException(status_code=400, detail="No feedback updates provided.")
    if "message" in updates:
        updates["message"] = sanitize_text(updates["message"], 220)
        if not updates["message"]:
            raise HTTPException(status_code=400, detail="Feedback message is required.")

    if hasattr(repository, "update_item"):
        updated = repository.update_item("feedback", feedback_id, updates)
        if not updated:
            raise HTTPException(status_code=404, detail="Feedback not found.")
        return updated

    item = next((entry for entry in data["feedback"] if int(entry.get("id", 0)) == feedback_id), None)
    if not item:
        raise HTTPException(status_code=404, detail="Feedback not found.")
    item.update(updates)
    repository.write_data(data)
    return item


@app.delete("/api/feedback/{feedback_id}")
def delete_feedback(feedback_id: int, authorization: str | None = Header(default=None)) -> dict[str, Any]:
    data = repository.read_data()
    require_auth(authorization, data)
    if hasattr(repository, "delete_item"):
        deleted = repository.delete_item("feedback", feedback_id)
    else:
        before = len(data["feedback"])
        data["feedback"] = [item for item in data["feedback"] if int(item.get("id", 0)) != feedback_id]
        deleted = len(data["feedback"]) < before
        if deleted:
            repository.write_data(data)
    if not deleted:
        raise HTTPException(status_code=404, detail="Feedback not found.")
    return {"deleted": True, "id": feedback_id}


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


@app.put("/api/comments/{comment_id}")
def update_comment(comment_id: int, payload: CommentUpdateRequest, authorization: str | None = Header(default=None)) -> dict[str, Any]:
    data = repository.read_data()
    require_auth(authorization, data)
    comment = sanitize_text(payload.comment, 220)
    if not comment:
        raise HTTPException(status_code=400, detail="Comment is required.")

    if hasattr(repository, "update_item"):
        updated = repository.update_item("comments", comment_id, {"comment": comment})
        if not updated:
            raise HTTPException(status_code=404, detail="Comment not found.")
        return updated

    item = next((entry for entry in data["comments"] if int(entry.get("id", 0)) == comment_id), None)
    if not item:
        raise HTTPException(status_code=404, detail="Comment not found.")
    item["comment"] = comment
    repository.write_data(data)
    return item


@app.delete("/api/comments/{comment_id}")
def delete_comment(comment_id: int, authorization: str | None = Header(default=None)) -> dict[str, Any]:
    data = repository.read_data()
    require_auth(authorization, data)
    if hasattr(repository, "delete_item"):
        deleted = repository.delete_item("comments", comment_id)
    else:
        before = len(data["comments"])
        data["comments"] = [item for item in data["comments"] if int(item.get("id", 0)) != comment_id]
        deleted = len(data["comments"]) < before
        if deleted:
            repository.write_data(data)
    if not deleted:
        raise HTTPException(status_code=404, detail="Comment not found.")
    return {"deleted": True, "id": comment_id}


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


@app.delete("/api/photos/{photo_id}")
def delete_photo(photo_id: int, authorization: str | None = Header(default=None)) -> dict[str, Any]:
    data = repository.read_data()
    require_auth(authorization, data)
    if hasattr(repository, "delete_item"):
        deleted = repository.delete_item("photos", photo_id)
    else:
        before = len(data["photos"])
        data["photos"] = [item for item in data["photos"] if int(item.get("id", 0)) != photo_id]
        deleted = len(data["photos"]) < before
        if deleted:
            repository.write_data(data)
    if not deleted:
        raise HTTPException(status_code=404, detail="Photo not found.")
    return {"deleted": True, "id": photo_id}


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


@app.exception_handler(RequestValidationError)
async def validation_exception_handler(_, exc: RequestValidationError) -> JSONResponse:
    first_error = exc.errors()[0] if exc.errors() else {}
    location = ".".join(str(item) for item in first_error.get("loc", []) if item != "body")
    message = first_error.get("msg", "Invalid request payload.")
    detail = f"{location}: {message}" if location else message
    return JSONResponse(status_code=422, content={"error": detail})


@app.exception_handler(Exception)
async def unhandled_exception_handler(_, exc: Exception) -> JSONResponse:
    return JSONResponse(status_code=500, content={"error": str(exc) or "Unexpected server error."})


# Mount frontend static files as fallback (after all routes)
project_root = BASE_DIR.parent
frontend_public_dir = project_root / "public"
if frontend_public_dir.exists():
    app.mount("/", StaticFiles(directory=str(frontend_public_dir), html=True), name="frontend")
