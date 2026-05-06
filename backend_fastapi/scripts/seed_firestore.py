from __future__ import annotations

import json
import os
from pathlib import Path

import firebase_admin
from firebase_admin import credentials, firestore

BASE_DIR = Path(__file__).resolve().parent.parent
DATA_FILE = BASE_DIR / 'data' / 'db.json'
CREDENTIALS_PATH = os.getenv('FIREBASE_CREDENTIALS_PATH', '')

if not CREDENTIALS_PATH:
    raise SystemExit('Set FIREBASE_CREDENTIALS_PATH before running this script.')

payload = json.loads(DATA_FILE.read_text(encoding='utf-8'))
app = firebase_admin.initialize_app(credentials.Certificate(CREDENTIALS_PATH))
db = firestore.client(app=app)

for collection_name in ['locations', 'visits', 'feedback', 'comments', 'users', 'photos']:
    collection = db.collection(collection_name)
    for doc in collection.stream():
        doc.reference.delete()
    for item in payload.get(collection_name, []):
        collection.document(str(item['id'])).set(item)
    print(f'Seeded {collection_name}: {len(payload.get(collection_name, []))}')
