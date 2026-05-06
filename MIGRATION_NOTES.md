# Migration Notes

New stack added alongside the original implementation:

- `frontend_flutter/`: Flutter frontend rebuild
- `backend_fastapi/`: FastAPI backend rebuild
- `backend_fastapi/scripts/seed_firestore.py`: Firestore seeding helper

The original `public/`, `server.js`, and `data/db.json` files were left in place as reference material while rebuilding the new stack.
