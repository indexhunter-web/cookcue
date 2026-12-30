# Cookcue AI Backend

Server-side proxy for Cookcue AI features so API keys never ship inside the Flutter mobile app.

## Setup
1. Configure `backend/.env` (never commit `.env`):
   - `PORT=8787`
   - `NVIDIA_API_KEY=...`
   - `FIREBASE_PROJECT_ID=cookcue-4dfbd`
   - `REQUIRE_FIREBASE_AUTH=false` (set `true` in production to require valid Firebase ID tokens)
2. Start the server:
   ```bash
   npm start
   ```
3. For USB-connected Android testing:
   ```bash
   adb reverse tcp:8787 tcp:8787
   ```
   Then the phone talks to `http://127.0.0.1:8787` (default in the app) or your deployed HTTPS backend URL configured in **Profile -> Cookcue AI server**.
