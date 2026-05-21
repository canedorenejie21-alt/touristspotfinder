from __future__ import annotations

import json
from typing import Any

from sqlalchemy.orm import Session

from . import models


MODEL_BY_COLLECTION = {
    "locations": models.Location,
    "visits": models.Visit,
    "feedback": models.Feedback,
    "comments": models.Comment,
    "users": models.User,
    "photos": models.Photo,
}


def next_id(db: Session, model: type) -> int:
    current = db.query(model).order_by(model.id.desc()).first()
    return int(current.id) + 1 if current else 1


def model_to_dict(item: Any) -> dict[str, Any]:
    data = {column.name: getattr(item, column.name) for column in item.__table__.columns}
    if isinstance(item, models.Location):
        data["tags"] = json.loads(data.get("tags") or "[]")
    return data


def list_items(db: Session, collection: str) -> list[dict[str, Any]]:
    model = MODEL_BY_COLLECTION[collection]
    items = db.query(model).order_by(model.id.asc()).all()
    return [model_to_dict(item) for item in items]


def get_item(db: Session, collection: str, item_id: int) -> dict[str, Any] | None:
    item = db.get(MODEL_BY_COLLECTION[collection], item_id)
    return model_to_dict(item) if item else None


def replace_collection(db: Session, collection: str, items: list[dict[str, Any]]) -> None:
    model = MODEL_BY_COLLECTION[collection]
    db.query(model).delete()
    for item in items:
        payload = dict(item)
        if collection == "locations":
            payload["tags"] = json.dumps(payload.get("tags") or [])
        db.add(model(**payload))


def update_item(db: Session, collection: str, item_id: int, updates: dict[str, Any]) -> dict[str, Any] | None:
    model = MODEL_BY_COLLECTION[collection]
    item = db.get(model, item_id)
    if item is None:
        return None
    for key, value in updates.items():
        if key == "tags":
            value = json.dumps(value or [])
        if hasattr(item, key):
            setattr(item, key, value)
    db.commit()
    db.refresh(item)
    return model_to_dict(item)


def delete_item(db: Session, collection: str, item_id: int) -> bool:
    item = db.get(MODEL_BY_COLLECTION[collection], item_id)
    if item is None:
        return False
    db.delete(item)
    db.commit()
    return True
