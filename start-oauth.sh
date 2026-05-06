#!/bin/bash
# Quick startup script for Tourism Guide PH with real OAuth

set -e

echo "=========================================="
echo "Tourism Guide PH - Real OAuth Server"
echo "=========================================="
echo ""

ENV=${1:-development}

# Check if .env exists
if [ ! -f "backend_fastapi/.env" ]; then
    echo "ERROR: backend_fastapi/.env not found!"
    echo ""
    echo "Setup instructions:"
    echo "  1. cp backend_fastapi/.env.production backend_fastapi/.env"
    echo "  2. Edit backend_fastapi/.env and fill in:"
    echo "     - JWT_SECRET (generate: python3 -c 'import secrets; print(secrets.token_hex(32))')"
    echo "     - GOOGLE_CLIENT_ID and GOOGLE_CLIENT_SECRET"
    echo "     - FACEBOOK_APP_ID and FACEBOOK_APP_SECRET"
    echo "     - For production: PRODUCTION_ORIGINS, PRODUCTION_OAUTH_REDIRECT_URI, etc."
    echo ""
    echo "For development, you can use localhost OAuth redirects."
    echo "For production, set NODE_ENV=production and use HTTPS URLs."
    exit 1
fi

# Check if venv exists
if [ ! -d "backend_fastapi/.venv" ]; then
    echo "Creating Python virtual environment..."
    cd backend_fastapi
    python3 -m venv .venv
    source .venv/bin/activate
    pip install -r requirements.txt
    cd ..
fi

if [ "$ENV" = "production" ]; then
    echo "Starting in PRODUCTION mode..."
    export NODE_ENV=production
    FRONTEND_URL="https://yourdomain.com  (set PRODUCTION_ORIGINS in .env)"
else
    echo "Starting in DEVELOPMENT mode..."
    FRONTEND_URL="http://localhost:8000"
fi

echo ""
echo "Frontend URL: $FRONTEND_URL"
echo "API docs: ${FRONTEND_URL}/docs"
echo ""
echo "Press Ctrl+C to stop the server"
echo ""

cd backend_fastapi
source .venv/bin/activate
uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
