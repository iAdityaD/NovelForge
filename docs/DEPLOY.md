# Builds and deploys

| What | Where | Built by | When |
|---|---|---|---|
| Android APK | [Releases](https://github.com/iAdityaD/NovelForge/releases), newest always at `https://github.com/iAdityaD/NovelForge/releases/latest/download/NovelForge.apk` | `.github/workflows/ci.yml` | Every merge to `main` (pull requests: APK as a workflow artifact only) |
| Web preview | `https://iadityad.github.io/NovelForge/` | `.github/workflows/web.yml` | Every merge to `main` |

## Android APK (DECISIONS.md D34)

After the engine and app checks pass on `main`, CI builds a release APK,
signs it with the project key (D23) and publishes it as a GitHub Release
named `build-<run number>`, marked *Latest*, with the merged changes as
release notes. The 10 newest builds are kept; older releases and their tags
are deleted. The run number is also the APK's version code, so each build
installs over the previous one.

### Signing secrets (once)

Repository **Settings → Secrets and variables → Actions → New repository
secret**:

| Secret | Value |
|---|---|
| `ANDROID_KEYSTORE_BASE64` | The whole content of `signing/novelforge-release.jks.base64.txt` from the project files |
| `ANDROID_KEYSTORE_PASSWORD` | The content of `signing/keystore-password.txt` |

Without them the APK is signed with the runner's throwaway debug key (a
warning shows in the run), and every build would need an uninstall first.
The key and password never go in the repository.

### Installing on a phone

Open the stable link above on the phone, download `NovelForge.apk`, and
allow installing from the browser when Android asks. Later builds install
over it and keep your data.

## Web preview (DECISIONS.md D32)

Repository **Settings → Pages → Build and deployment → Source: GitHub
Actions**, once. Every push to `main` (or *Actions → Web → Run workflow*)
then publishes the site. Pull requests only build it.

### Building locally

```bash
./scripts/fetch_web_assets.sh               # sqlite3.wasm + drift_worker.js
cd app && flutter build web --release --no-web-resources-cdn
cd build/web && python3 -m http.server 8080 # http://localhost:8080
```

### What the web preview can and cannot do

Library, Updates, History, settings and the browser's screens all work and
keep their data in the browser. Pages open in a frame, which many sites
refuse; the ad-blocker, reader mode, fetching chapter lists and update
checks need the Android app's WebView (D32).
