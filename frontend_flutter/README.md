# Flutter Frontend

This Flutter app mirrors the original Tourism Guide PH interface and talks to the new FastAPI backend.

## Run locally

```bash
cd frontend_flutter
flutter pub get
flutter run -d chrome --dart-define=API_BASE_URL=http://localhost:8000
```

For Android or desktop, use the same `API_BASE_URL` pointing to the FastAPI server.

## Notes

- The UI keeps the same visual direction: colors, cards, hero layout, map section, analytics, comments, feedback, and photo gallery.
- Authentication, CRUD actions, analytics, nearest-location lookup, and directions are now driven through the FastAPI service.
- The app stores the backend access token with `shared_preferences` so sessions can persist across launches.
