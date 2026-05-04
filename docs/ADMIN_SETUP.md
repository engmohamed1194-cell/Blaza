# Blaza Staff Ops — Admin setup

## 1) Firebase project

1. Create a Firebase project.
2. Enable **Authentication → Email/Password**.
3. Enable **Firestore**, **Storage**, **Cloud Functions**, **Cloud Messaging**.
4. Register a **Web** app (for `web_admin`) and an **Android** app package `com.blaza.staff.employee`.
5. Download `google-services.json` into `apps/mobile_employee/android/app/google-services.json` (replace the committed template).
6. Run FlutterFire (recommended) or paste keys into:
   - `apps/mobile_employee/lib/firebase_options.dart`
   - `apps/web_admin/lib/firebase_options.dart`

## 2) Deploy backend

```bash
cd firebase/functions
npm ci
npm run build
cd ..
firebase deploy
```

Set Functions environment (optional, for GitHub proxy):

```bash
firebase functions:config:set github.repo="OWNER/REPO"
# or use v2 params / .env as per Firebase docs; this repo reads process.env.GITHUB_REPO in `getLatestGitHubRelease`.
```

## 3) Bootstrap first admin

1. In Firebase Console → Authentication, create the first user (email/password).
2. In Firestore, create `users/{thatAuthUid}` with at least:

```json
{
  "displayName": "Owner",
  "role": "admin",
  "branchId": "HQ",
  "status": "active"
}
```

3. Set custom claims for that UID (Firebase Console → custom claims is not UI; use Admin SDK locally or a one-off script). Easiest path: temporarily expose a callable or use Firebase CLI extension — for MVP, run a one-off Node script using `firebase-admin` with a service account to:

```js
await admin.auth().setCustomUserClaims(uid, { admin: true, manager: false, employee: false });
```

After claims exist, the admin can use callable functions (`createEmployee`, `upsertBranch`, etc.).

## 4) Tenant + GitHub updates

In the admin dashboard **Tenant** tab, set:

- `githubRepo` like `YourOrg/Blaza-App` (the repo that publishes GitHub Releases with an `.apk` asset).

Employee app compares `pubspec.yaml` version with the latest release tag `vX.Y.Z`.

## 5) Web admin build

```bash
cd apps/web_admin
flutter pub get
flutter run -d chrome
```

Production hosting: Firebase Hosting, Cloudflare Pages, or any static host after `flutter build web`.
