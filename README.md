# KinderSicherung – transparent parental control (Flutter + FastAPI)

An Android app with **parent mode** and **child mode**. The parent sees which apps are
installed on the child's phone, how long each app was used today, and when apps are
installed or removed. Supervision is **consent-based and visible**: the child sees what is
shared, a permanent notification shows that supervision is active, and the child can end it at any time.

## Features

| Parent | Child |
|---|---|
| Create a family, generate 15-minute pair codes | Pair with a code after explicit consent |
| Device list with last sync | Permanent "Supervision is active" notification |
| Searchable list of installed apps | Sees what is shared (consent screen) |
| Screen time per app (today) | Grants *Usage access* manually in system settings |
| Install/removal log (new-app alerts) | "End supervision" button (deletes the device on the server) |
| Remove a device + its data | Manual sync (and on every app start / resume) |

## What it deliberately does NOT do

- **No reading of Google searches / browser history, messages or photos.** Android does not allow this to a normal app, and the
  workarounds (accessibility keylogging, screen scraping) are stalkerware techniques. For web protection use
  Google Family Link or a filtering DNS (CleanBrowsing, NextDNS).
- **No hidden mode**: no hidden icon, no silent install, no disguised notification.
- **Android only.** iOS does not allow listing other apps (Apple's Screen Time API would be a separate project).

## Architecture

```
Flutter app (parent / child)  ──HTTPS──▶  FastAPI + SQLite
        │                                  tokens stored as SHA-256 hashes
        └── Kotlin MethodChannel: PackageManager (launcher apps),
            UsageStatsManager (screen time), notification
```

Security notes:
- Tokens are random (`secrets.token_urlsafe(32)`), only their SHA-256 hashes are stored in the DB.
- Pair codes: 8 characters, single use, expire after 15 minutes.
- Input limits via Pydantic, only the last 30 reports per device are kept.
- Apps are listed via a `<queries>` launcher intent, so **no `QUERY_ALL_PACKAGES`** (Play-policy friendly).

## Run it

### 1. Backend
```bash
cd backend
python -m venv .venv && source .venv/bin/activate
pip install -r requirements.txt
uvicorn main:app --host 0.0.0.0 --port 8000
# API docs: http://localhost:8000/docs
```
Or with Docker: `docker build -t kindersicherung-api backend && docker run -p 8000:8000 kindersicherung-api`

### 2. App
Needs the Flutter SDK (3.22+) and Android Studio / an Android device.
```bash
cd app
./setup.sh      # flutter create (Android scaffold) + copy MainActivity.kt + AndroidManifest.xml
flutter run
```
- Browser test (`flutter run -d chrome`): works for the parent screens, use `http://localhost:8000`. The child functions (app list, screen time, notification) need a real Android device or emulator.
- Emulator: the default server URL `http://10.0.2.2:8000` reaches your computer.
- Real phone: enter `http://<your-PC-IP>:8000` on the first screen.

### 3. Try it
1. Phone/emulator A: **"I'm a parent"** → a pair code appears.
2. Phone/emulator B: **"This is the child's phone"** → enter code, name, agree → **Connect**.
3. On B tap **Grant** for usage access, come back → it syncs.
4. On A open the device: tabs *Apps*, *Screen time*, *Changes*.

## Before real use

- Put the backend behind **HTTPS** (Caddy/nginx/Traefik) and remove `android:usesCleartextTraffic="true"` from the manifest.
- Add rate limiting (e.g. `slowapi`) to `/pair`.
- Parent login is token-only (the token lives on the parent phone). For multiple parent phones add e-mail/password or passkeys.
- Background sync (WorkManager) is not included: it syncs when the child app is opened. Natural next step.
- Tell your child openly what the app does. That's the legal and the pedagogical basis (in the EU: GDPR / parental custody).

## Roadmap ideas
Daily time limits per app · WorkManager background sync · push alerts (FCM) · weekly report · Web dashboard · tests (pytest + Flutter widget tests)

## License
MIT
