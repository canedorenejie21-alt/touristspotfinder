from __future__ import annotations

import json
from pathlib import Path
from typing import Any
from uuid import uuid4

from sqlalchemy import inspect

from . import crud, models
from .database import DATABASE_BACKEND, SessionLocal, engine, init_db


COLLECTIONS = ("locations", "visits", "feedback", "comments", "users", "photos")
DELETE_ORDER = ("photos", "comments", "feedback", "visits", "users", "locations")
INSERT_ORDER = ("locations", "users", "visits", "feedback", "comments", "photos")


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


class SqlAlchemyRepository:
    def __init__(self, seed_file: Path, upload_dir: Path) -> None:
        self.seed_file = seed_file
        self.upload_dir = upload_dir
        init_db()
        self.seed_from_json_if_empty()

    def seed_from_json_if_empty(self) -> None:
        with SessionLocal() as db:
            has_locations = db.query(models.Location).first() is not None
            if has_locations or not self.seed_file.exists():
                return
            data = ensure_data_shape(json.loads(self.seed_file.read_text(encoding="utf-8")))
            self.replace_all(db, data)
            db.commit()

    def replace_all(self, db, data: dict[str, list[dict[str, Any]]]) -> None:
        payload = ensure_data_shape(data)
        for collection in DELETE_ORDER:
            db.query(crud.MODEL_BY_COLLECTION[collection]).delete()
        db.flush()

        for collection in INSERT_ORDER:
            model = crud.MODEL_BY_COLLECTION[collection]
            for item in payload[collection]:
                record = dict(item)
                if collection == "locations":
                    record["tags"] = json.dumps(record.get("tags") or [])
                db.add(model(**record))
            db.flush()

    def read_data(self) -> dict[str, list[dict[str, Any]]]:
        with SessionLocal() as db:
            data = {collection: crud.list_items(db, collection) for collection in COLLECTIONS}
        data["sessions"] = []
        return ensure_data_shape(data)

    def write_data(self, data: dict[str, list[dict[str, Any]]]) -> None:
        with SessionLocal() as db:
            self.replace_all(db, data)
            db.commit()

    def update_item(self, collection: str, item_id: int, updates: dict[str, Any]) -> dict[str, Any] | None:
        with SessionLocal() as db:
            return crud.update_item(db, collection, item_id, updates)

    def delete_item(self, collection: str, item_id: int) -> bool:
        with SessionLocal() as db:
            return crud.delete_item(db, collection, item_id)

    def health(self) -> dict[str, Any]:
        inspector = inspect(engine)
        with SessionLocal() as db:
            return {
                "database": DATABASE_BACKEND,
                "tables": sorted(inspector.get_table_names()),
                "locations": db.query(models.Location).count(),
                "users": db.query(models.User).count(),
            }

    def upload_photo(self, image_bytes: bytes, content_type: str, file_name: str) -> str:
        extension = Path(file_name).suffix.lower() or ".jpg"
        safe_name = f"{uuid4().hex}{extension}"
        target = self.upload_dir / safe_name
        target.write_bytes(image_bytes)
        return f"/uploads/{safe_name}"
