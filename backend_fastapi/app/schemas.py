from __future__ import annotations

from pydantic import BaseModel, ConfigDict, EmailStr, Field


class ManualLoginRequest(BaseModel):
    email: EmailStr
    password: str = Field(min_length=1)


class RegisterRequest(BaseModel):
    displayName: str = Field(min_length=1, max_length=60)
    email: EmailStr
    password: str = Field(min_length=6, max_length=72)


class VisitRequest(BaseModel):
    note: str = Field(default="", max_length=180)
    latitude: float = Field(ge=-90, le=90)
    longitude: float = Field(ge=-180, le=180)
    locationId: int | None = None
    customPlaceName: str = Field(default="", max_length=80)


class FeedbackRequest(BaseModel):
    locationId: int | None = None
    rating: int = Field(ge=1, le=5)
    message: str = Field(min_length=1, max_length=220)


class CommentRequest(BaseModel):
    comment: str = Field(min_length=1, max_length=220)


class PhotoRequest(BaseModel):
    locationId: int
    caption: str = Field(default="", max_length=180)
    imageData: str = Field(min_length=1)
    fileName: str = Field(min_length=1, max_length=160)


class LocationUpdateRequest(BaseModel):
    name: str | None = Field(default=None, min_length=1, max_length=120)
    region: str | None = Field(default=None, pattern="^(Luzon|Visayas|Mindanao)$")
    province: str | None = Field(default=None, min_length=1, max_length=80)
    city: str | None = Field(default=None, min_length=1, max_length=80)
    latitude: float | None = Field(default=None, ge=-90, le=90)
    longitude: float | None = Field(default=None, ge=-180, le=180)
    description: str | None = Field(default=None, max_length=500)
    tags: list[str] | None = None


class VisitUpdateRequest(BaseModel):
    note: str | None = Field(default=None, max_length=180)
    latitude: float | None = Field(default=None, ge=-90, le=90)
    longitude: float | None = Field(default=None, ge=-180, le=180)
    locationId: int | None = None
    customPlaceName: str | None = Field(default=None, max_length=80)


class FeedbackUpdateRequest(BaseModel):
    rating: int | None = Field(default=None, ge=1, le=5)
    message: str | None = Field(default=None, min_length=1, max_length=220)
    locationId: int | None = None


class CommentUpdateRequest(BaseModel):
    comment: str = Field(min_length=1, max_length=220)


class TourismResponseModel(BaseModel):
    model_config = ConfigDict(populate_by_name=True)
