# Blaza Staff Ops (MVP)

Internal staff operations for **Blaza Cafe & Restaurant**: GPS attendance (with offline queue + sync), payroll + payslip PDFs, role-based admin/manager dashboard, FCM notifications, and GitHub Releases APK distribution with in-app update checks.

## Repo layout

- `apps/mobile_employee` — Flutter **Android** employee app (**release APK only**, not AAB).
- `apps/web_admin` — Flutter **Web** admin/manager dashboard.
- `packages/blaza_core` — shared utilities (semver compare for updates).
- `firebase/` — Firestore rules/indexes, Storage rules, Cloud Functions (TypeScript).
- `scripts/` — helper scripts (e.g. generate signing keystore **outside** the repo).

## Prerequisites

- Flutter SDK (stable)
- Node.js 20+ (for Cloud Functions)
- Firebase CLI (`npm i -g firebase-tools`)
- JDK `keytool` (for release signing; ships with Android Studio / a JDK install)

## Firebase setup

1. Create a Firebase project and register:
   - Android app id **`com.blaza.staff.employee`**
   - Web app (for admin dashboard)
2. Replace Android config:
   - Put your real `google-services.json` in `apps/mobile_employee/android/app/` (a template is committed for CI/local scaffolding).
3. Replace Firebase options Dart files:
   - `apps/mobile_employee/lib/firebase_options.dart`
   - `apps/web_admin/lib/firebase_options.dart`  
   Recommended: `dart pub global activate flutterfire_cli` then `flutterfire configure` per app directory.
4. Set `.firebaserc` project id in `firebase/.firebaserc`.
5. Deploy:

```bash
cd firebase/functions
npm ci
npm run build
cd ..
firebase deploy
```

See **[docs/ADMIN_SETUP.md](docs/ADMIN_SETUP.md)** for bootstrap (first admin + custom claims).

---

## Download the employee APK (GitHub Releases)

The CI workflow builds a **signed release APK** (never an AAB) and attaches it to **GitHub Releases** when you push a version tag.

1. Open your repository on GitHub.
2. Go to **Releases** (right sidebar or `https://github.com/<OWNER>/<REPO>/releases`).
3. Open the release whose tag matches **`vX.Y.Z`** (example: `v1.0.0`).
4. Under **Assets**, download **`blaza_staff_vX.Y.Z.apk`** (the filename includes the same tag, e.g. `blaza_staff_v1.0.0.apk`).

**Manual CI runs** (`workflow_dispatch`): you can set the workflow input **version_tag** (e.g. `v1.0.0-test`) so the artifact is named `blaza_staff_v1.0.0-test.apk`; the APK is attached as a **workflow artifact** unless you pushed a real git tag (only tag pushes attach to a GitHub Release automatically).

---

## Enable “Install unknown apps” (side-loading)

Android blocks APKs that did not come from the Play Store until you allow installation for the app that **opens** the file (Chrome, Files, Gmail, etc.).

**Android 8+**

1. Open **Settings**.
2. Search for **Install unknown apps** (or **Special app access** → **Install unknown apps**).
3. Select the app you use to open the APK (for example **Chrome** or **Files**).
4. Turn on **Allow from this source**.
5. Open the downloaded `blaza_staff_vX.Y.Z.apk` again and tap **Install**.

**Older Android**

Use **Settings → Security → Unknown sources** (wording varies by manufacturer) and enable it for installation, then open the APK.

After installation you can disable the permission again if you prefer.

---

## Login (employees vs admins)

### Employee app (Blaza Staff APK)

1. Open **Blaza Staff**.
2. Sign in with the **email** and **password** your administrator created in Firebase Authentication.
3. The app loads your Firestore profile (`users/<yourUid>`). If **`status`** is **`disabled`**, you will see an account-disabled screen and cannot check in.
4. Eligible employees must have Auth **custom claims** with **`employee: true`** (set during onboarding / admin scripts). If you sign in with an admin-only account, the app will tell you to use the web dashboard instead.

### Admin / manager dashboard (Web)

1. Deploy or run **`apps/web_admin`** (see below).
2. Sign in with an account that has **`admin: true`** or **`manager: true`** claims plus a matching `users/<uid>` profile (including **`branchId`** for managers).

Roles and **`users/{uid}.status`** are enforced in Firestore rules and Cloud Functions; sensitive actions (payroll, disabling staff, attendance submission) go through the backend.

---

## Release signing keystore (local generation — never commit)

Keystore files **`*.jks` / `*.keystore`** must **not** be committed. Generate once and store **only** in:

- a secure folder on your machine (e.g. `%USERPROFILE%\secrets\` or `~/secrets/`), and  
- **GitHub Actions secrets** for CI (see next section).

**Windows (PowerShell)** — from repo root:

```powershell
.\scripts\generate_upload_keystore.ps1
```

**macOS / Linux (bash)**:

```bash
chmod +x scripts/generate_upload_keystore.sh
./scripts/generate_upload_keystore.sh ~/secrets/blaza-upload-keystore.jks upload
```

Remember the **keystore password**, **key alias** (default `upload`), and **key password** you enter in `keytool`.

### Encode keystore for GitHub Actions

Create repository secrets (Settings → Secrets and variables → Actions):

| Secret | Value |
|--------|--------|
| `RELEASE_KEYSTORE_BASE64` | Full file as **single-line** Base64 (see scripts’ output hints). |
| `RELEASE_STORE_PASSWORD` | Keystore password |
| `RELEASE_KEY_ALIAS` | Usually `upload` |
| `RELEASE_KEY_PASSWORD` | Key password |

Optional but recommended for CI:

| Secret | Purpose |
|--------|---------|
| `GOOGLE_SERVICES_JSON_BASE64` | Single-line Base64 of your real `google-services.json` |

If `RELEASE_KEYSTORE_BASE64` is omitted, CI still builds **`app-release.apk`** signed with the **debug** key (fine for experiments; **not** for production installs you want to upgrade in place).

---

## GitHub Releases + CI

Workflow: **[.github/workflows/android_release_apk.yml](.github/workflows/android_release_apk.yml)**

- **Build command**: `flutter build apk --release` (APK only; **not** `appbundle`).
- **Release asset name**: **`blaza_staff_vX.Y.Z.apk`** where **`vX.Y.Z`** is the **git tag** (e.g. tag `v1.2.3` → asset `blaza_staff_v1.2.3.apk`).
- **Trigger a release build**: push an annotated or lightweight tag matching `v*`:

```bash
git tag v1.0.0
git push origin v1.0.0
```

### Versioning

- Keep **marketing version** in **`apps/mobile_employee/pubspec.yaml`** as `version: x.y.z+build` aligned with your tags.
- Prefer tagging **`vX.Y.Z`** to match what users see in Releases and in the in-app update check.

---

## Employee app features (MVP)

- **Arabic + English** UI (toolbar language icon); RTL layout for Arabic. Preference is saved on device; first launch follows the phone language when no preference exists yet.
- GPS check-in/out (server-side radius validation via `submitAttendance` callable).
- Offline queue (encrypted Hive) + automatic/manual sync when connectivity returns.
- Payslips list + open PDF via short-lived signed URL (`getPayslipDownloadUrl`).
- Update check: reads `tenants/default.githubRepo` then `getLatestGitHubRelease` callable (fallback: public GitHub API).
- FCM token registration (`setMyFcmToken`) + reminders / late / payroll notifications from Functions.

---

## Admin dashboard (MVP)

Run locally:

```bash
cd apps/web_admin
flutter pub get
flutter run -d chrome
```

Tabs (admin): Tenant, Branches, Staff (remote disable), Attendance, Payroll (run + PDF), Rules/Adjustments.  
Tabs (manager): Branches (read), Staff (read), Attendance (branch-scoped).

---

## Security notes

- Sensitive writes go through **Cloud Functions** (`submitAttendance`, `runPayroll`, `setUserStatus`, …).
- Firestore/Storage rules enforce RBAC + manager branch scoping.
- Anti-spoof GPS is **best-effort** (accuracy flags, mock indicator when available).

---

## License

Private / internal use only (not for Play Store distribution).
