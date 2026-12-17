# Deploying the web preview

The web build of the app (DECISIONS.md D32) is published by
`.github/workflows/web.yml` on every push to `main`:

| Where | Address | Needs |
|---|---|---|
| GitHub Pages | `https://iadityad.github.io/NovelForge/` | Pages turned on once (below) |
| Firebase Hosting | `https://<project-id>.web.app` | A Firebase project, a service account secret and a project id variable (below) |

Pull requests build the site, and once Firebase is set up each pull request
gets a preview link (kept 7 days) in a comment.

## GitHub Pages (once)

Repository **Settings → Pages → Build and deployment → Source: GitHub
Actions**. The next push to `main` (or *Actions → Web → Run workflow*)
publishes the site.

## Firebase Hosting (once)

1. In the [Firebase console](https://console.firebase.google.com/), create a
   project (or pick one) and open **Build → Hosting → Get started**. Note
   the project id (for example `novelforge-1234`).
2. Create a deploy key: [Google Cloud console](https://console.cloud.google.com/iam-admin/serviceaccounts)
   → your project → **Create service account**, name `github-deploy`, roles
   **Firebase Hosting Admin** and **API Keys Viewer** (plus **Service Account
   User** for preview channels) → **Keys → Add key → JSON**. Or run
   `firebase init hosting:github` from the repository root, which does this
   and step 3 for you.
3. In GitHub: **Settings → Secrets and variables → Actions**
   - Secret `FIREBASE_SERVICE_ACCOUNT`: the whole JSON key file.
   - Variable `FIREBASE_PROJECT_ID`: the project id.
4. Delete the downloaded JSON key from your computer.

Until both are set, the Firebase job is skipped with a notice.

## Building locally

```bash
./scripts/fetch_web_assets.sh               # sqlite3.wasm + drift_worker.js
cd app && flutter build web --release --no-web-resources-cdn
cd build/web && python3 -m http.server 8080 # http://localhost:8080
```

## What the web preview can and cannot do

Library, Updates, History, settings and the browser's screens all work and
keep their data in the browser. Pages open in a frame, which many sites
refuse; the ad-blocker, reader mode, fetching chapter lists and update
checks need the Android app's WebView (D32).
