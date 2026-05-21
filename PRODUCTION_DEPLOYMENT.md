# Production Deployment

Use the FastAPI backend with Neon PostgreSQL.

## Required Environment Variables

```env
NODE_ENV=production
JWT_SECRET=<strong-random-secret>
DATABASE_URL=<your Neon PostgreSQL URL with sslmode=require>
PRODUCTION_ORIGINS=https://yourdomain.com
DATA_FILE=./data/db.json
UPLOAD_DIR=./uploads
```

## Render

1. Push the repository to GitHub.
2. Create a Render Web Service.
3. Use the included `render.yaml`.
4. Add `DATABASE_URL` from Neon in Render environment variables.
5. Let Render generate or set your own `JWT_SECRET`.
6. Deploy.

## Verify

Open:

```text
https://your-service.onrender.com/api/health
```

Expected:

```json
"database": "postgresql"
```

## Notes

- The app uses email/password auth only.
- Uploaded photos use the server upload folder. For long-term production, use persistent object storage.
- Restrict `PRODUCTION_ORIGINS` to your real frontend domain before public release.
