---
name: Blaza Staff Ops MVP
overview: Production-ready internal staff operations system (Flutter mobile + admin dashboard + Firebase Auth/Firestore) with GPS attendance, payroll basics, remote employee disable, offline attendance sync, and GitHub Releases APK distribution with in-app update checks.
todos:
  - id: firebase-foundation
    content: "Create Firebase project scaffolding: Auth roles via custom claims, Firestore collections, rules, indexes, and core Cloud Functions entrypoints."
    status: completed
  - id: rbac-disable
    content: Implement RBAC across mobile/web and add remote employee disable that blocks attendance and restricts access.
    status: completed
  - id: attendance-online
    content: Implement GPS check-in/out with branch radius validation, timestamps, and derived daily summaries.
    status: completed
  - id: attendance-offline
    content: Add offline attendance queue with encrypted storage, idempotent sync, and server-side validation/flagging.
    status: completed
  - id: payroll-mvp
    content: Implement penalties/incentives, monthly payroll run, payslip generation + viewing.
    status: completed
  - id: pdf-export
    content: Generate payslip PDFs via Cloud Function and store in Firebase Storage with secure download links.
    status: completed
  - id: notifications
    content: "Add FCM notifications: reminders, late alerts, salary notifications."
    status: completed
  - id: github-update-check
    content: Add GitHub Releases version check and update prompt; optionally proxy via Cloud Function for private repo/rate limits.
    status: completed
  - id: apk-release-ci
    content: Add GitHub Actions workflow to build signed release APK and publish to GitHub Releases; write README install/login steps.
    status: completed
isProject: false
---

## Scope (MVP)
- **Mobile (Employee)**: login, check-in/out (GPS + branch radius), offline check-in/out queue + later sync, attendance history, payslips, notifications.
- **Admin dashboard (Owner/Branch Manager)**: branches, employees, remote disable/enable employee, attendance overview (late/early/absent), payroll run + payslip PDF export.
- **Backend (Firebase)**: Auth + Firestore + Cloud Functions + FCM.
- **Distribution**: signed **release APK** published to GitHub Releases; app performs **update check** (version compare) and **prompts user to download** latest APK.

## Key assumptions (can be changed later)
- **Dashboard tech**: Flutter Web (same monorepo; faster MVP).
- **Attendance/payroll rules**: Simple monthly salary MVP (fixed monthly + late/early/absent penalties; incentives manual; no shift scheduling).
- **GitHub update**: Notify-only check (opens release page / direct asset URL; user installs manually).
- **Offline attendance**: Allowed when GPS available; store encrypted/signed local records; server accepts with validation and flags suspicious cases.

## Architecture
### Components
- **Flutter app** (mobile + web):
  - `apps/mobile_employee` (Android)
  - `apps/web_admin` (Flutter web)
- **Firebase project**:
  - **Auth**: email+password (admins/managers) + phone/password or email/password (employees) depending on your preference; all users are Firebase Auth users.
  - **Firestore**: canonical data store.
  - **Cloud Functions**: trusted writes/derivations (attendance finalization, payroll run, PDF generation, GitHub version check proxy if needed).
  - **FCM**: push notifications.

### Data flow (attendance)
```mermaid
flowchart TD
  Mobile[MobileEmployeeApp] -->|GPS+device_info| LocalQueue[LocalEncryptedQueue]
  LocalQueue -->|online_sync| Api[CloudFunctions]
  Api -->|validate_radius+policy| Db[(Firestore)]
  Api -->|derive| Summary[DailyMonthlySummaries]
  Admin[WebAdminDashboard] -->|read| Db
```

## Firestore data model (high-level)
- `tenants/{tenantId}`: company-level settings (e.g., default grace minutes, max offline backdate tolerance, GitHub repo info)
- `branches/{branchId}`:
  - `name`, `lat`, `lng`, `radiusMeters`, `isActive`
- `users/{uid}` (mirrors Auth uid):
  - `displayName`, `phone`, `role` (admin|manager|employee)
  - `branchId`, `status` (active|disabled)
  - `salaryType` (fixed|hourly), `baseSalary`, `hourlyRate` (optional)
  - `createdAt`, `lastSeenAt`, `deviceBindings` (hashed identifiers)
- `attendanceRecords/{recordId}`:
  - `uid`, `branchId`, `type` (checkin|checkout)
  - `tsClient`, `tsServer`, `lat`, `lng`, `accuracyM`
  - `source` (online|offline_sync)
  - `flags` (fakeGpsSuspected, tooOld, lowAccuracy, mockLocationEnabled)
- `attendanceDays/{uid_yyyyMMdd}`:
  - `uid`, `date`, `checkInTs`, `checkOutTs`, `workedMinutes`, `lateMinutes`, `earlyLeaveMinutes`, `status`
- `penaltyRules/{ruleId}`:
  - `name`, `type` (late|absent|early_leave|manual), `amount`, `enabled`
- `adjustments/{adjId}`:
  - `uid`, `month`, `kind` (penalty|incentive), `amount`, `reason`, `createdBy`, `createdAt`, `autoAppliedFromRuleId?`
- `payrollRuns/{runId}`:
  - `month`, `branchId?`, `status`, `generatedAt`, `generatedBy`
- `payslips/{uid_month}`:
  - `uid`, `month`, `gross`, `penaltiesTotal`, `incentivesTotal`, `net`
  - `pdfStoragePath` (or base64 if you must, but prefer Storage)

## Security & RBAC
- **Custom claims** for roles (`admin`, `manager`, `employee`) set by Cloud Function.
- **Firestore security rules**:
  - Employees can read their own profile, their own attendance, their own payslips.
  - Managers can read branch employees + branch attendance summaries; cannot change roles/claims.
  - Admin can manage all branches/employees/rules/payroll.
  - **Remote disable**: `users/{uid}.status == disabled` blocks attendance writes + blocks login-sensitive reads in app UX.
- **All sensitive writes** (attendance finalization, payroll run, setting role/disable) go through **Cloud Functions**.

## GPS validation & anti-fake-GPS (best-effort)
- **Radius check**: Haversine distance between user coordinates and branch coordinates <= `radiusMeters`.
- **Quality checks**: reject/flag if accuracy too large, stale location, impossible speed jump since last event.
- **Mock location detection** (Android): read `isMock` where available + detect developer options/mock location app if possible; always treat as heuristic and log `flags`.
- **Device binding**: store hashed Android ID/SSAID + app instance id; allow limited device changes per month; admin override.

## Offline attendance mode
- Store check-in/out locally using **encrypted local storage**.
- Each offline record includes:
  - `tsClient`, GPS, accuracy, device binding hash, and an app-generated UUID.
- On sync:
  - Cloud Function assigns `tsServer`, validates radius using captured GPS, applies tolerance (e.g., accept if `now - tsClient <= 6 hours`), and flags outliers.
  - Prevent duplicates by idempotency key (record UUID).

## Payroll MVP
- Monthly payroll generation:
  - Start from `baseSalary` (fixed).
  - Apply penalties/incentives from `adjustments` + auto rules (late/absent/early).
  - Generate `payslips` docs and PDF via Cloud Function.
- PDF export:
  - Generate PDF server-side (Cloud Function) -> store in Firebase Storage -> expose signed download URL.

## Notifications
- FCM topics or targeted tokens:
  - **Shift reminders** (MVP: scheduled reminders per branch or fixed times)
  - **Late alerts** (trigger on late check-in evaluation)
  - **Salary notifications** (after payroll run)

## GitHub Releases auto-update check
- Store app version in Flutter as `1.0.0+1`.
- At app launch / settings screen:
  - Call GitHub Releases API for latest release tag `vX.Y.Z`.
  - Compare semantic versions; if newer, show modal with:
    - release notes
    - button to open download URL (asset APK)
- Optional hardening:
  - Proxy via Cloud Function to avoid GitHub rate limiting + allow private repo token on server side.

## Repo structure (suggested)
- `[apps/mobile_employee/]`: Flutter app for employees
- `[apps/web_admin/]`: Flutter web admin dashboard
- `[firebase/functions/]`: Cloud Functions (TS)
- `[firebase/firestore.rules]`, `[firebase/firestore.indexes.json]`
- `[docs/]`: install steps, admin guide, ops runbook
- GitHub Actions:
  - `[.github/workflows/android_release_apk.yml]`: build signed release APK + attach to GitHub Release

## Release & signing (APK)
- Generate a **keystore** (kept out of repo) and store signing credentials in GitHub Secrets.
- CI builds **release APK** (not AAB), names it `blaza_staff_vX.Y.Z.apk`, uploads to release assets.
- README includes:
  - download steps
  - enable “Install unknown apps”
  - login process

## Implementation order
1. **Firebase foundation**: project config, Auth, Firestore schema, security rules skeleton, custom claims function.
2. **Core entities**: branches, users/employees, remote disable, role-based navigation (mobile/web).
3. **Attendance**: GPS capture, radius validation (online), history screens.
4. **Offline attendance**: encrypted queue + sync + idempotency + flags.
5. **Payroll MVP**: rules + adjustments + monthly run + payslip view.
6. **PDF export + Storage**.
7. **Notifications**: FCM integration + triggers.
8. **GitHub update check** + settings UI.
9. **CI for signed APK** + GitHub Releases + README.

## Testing & operational checks
- Unit tests for distance calc/version compare.
- Emulator/device tests for mock-location flagging.
- Firestore rules tests (admin/manager/employee access matrix).
- Smoke test release APK install + upgrade flow.
