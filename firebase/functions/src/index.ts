import { onCall, HttpsError } from "firebase-functions/v2/https";
import { onDocumentCreated } from "firebase-functions/v2/firestore";
import { onSchedule } from "firebase-functions/v2/scheduler";
import { logger } from "firebase-functions";
import * as admin from "firebase-admin";
import { PDFDocument, StandardFonts, rgb } from "pdf-lib";

admin.initializeApp();

const DEFAULT_TENANT_ID = "default";
const REGION = "us-central1";

type Role = "admin" | "manager" | "employee";

type CallableReq = { auth?: { uid: string; token: Record<string, unknown> }; data?: unknown };

function requireAuth(context: { auth?: { uid: string; token: Record<string, unknown> } }) {
  if (!context.auth?.uid) throw new HttpsError("unauthenticated", "Authentication required.");
  return context.auth;
}

function requireRole(context: { auth?: { uid: string; token: Record<string, unknown> } }, role: Role) {
  const auth = requireAuth(context);
  if (auth.token?.[role] !== true) throw new HttpsError("permission-denied", `Requires role: ${role}`);
  return auth;
}

function haversineMeters(a: { lat: number; lng: number }, b: { lat: number; lng: number }) {
  const R = 6371000;
  const toRad = (deg: number) => (deg * Math.PI) / 180;
  const dLat = toRad(b.lat - a.lat);
  const dLng = toRad(b.lng - a.lng);
  const lat1 = toRad(a.lat);
  const lat2 = toRad(b.lat);
  const s =
    Math.sin(dLat / 2) * Math.sin(dLat / 2) +
    Math.cos(lat1) * Math.cos(lat2) * Math.sin(dLng / 2) * Math.sin(dLng / 2);
  const c = 2 * Math.atan2(Math.sqrt(s), Math.sqrt(1 - s));
  return R * c;
}

function dayId(uid: string, date: Date) {
  const yyyy = date.getUTCFullYear();
  const mm = String(date.getUTCMonth() + 1).padStart(2, "0");
  const dd = String(date.getUTCDate()).padStart(2, "0");
  return `${uid}_${yyyy}${mm}${dd}`;
}

function dateOnlyUTC(date: Date) {
  return new Date(Date.UTC(date.getUTCFullYear(), date.getUTCMonth(), date.getUTCDate()));
}

function localMinutesFromUtc(ts: Date, offsetMin: number): number {
  const utcMin = ts.getUTCHours() * 60 + ts.getUTCMinutes();
  return ((utcMin + offsetMin) % 1440 + 1440) % 1440;
}

async function assertUserActive(uid: string) {
  const snap = await admin.firestore().doc(`users/${uid}`).get();
  if (!snap.exists) throw new HttpsError("failed-precondition", "User profile missing.");
  const status = snap.get("status");
  if (status !== "active") throw new HttpsError("permission-denied", "User is disabled.");
  return snap.data() as { branchId?: string; role?: string };
}

/** Admin: set custom claims + Firestore role */
export const setUserRole = onCall({ region: REGION }, async (req: CallableReq) => {
  requireRole(req, "admin");
  const data = (req.data ?? {}) as Record<string, unknown>;
  const uid = String(data.uid ?? "");
  const role = String(data.role ?? "") as Role;
  if (!uid) throw new HttpsError("invalid-argument", "uid required");
  if (!["admin", "manager", "employee"].includes(role)) throw new HttpsError("invalid-argument", "invalid role");

  const claims: Record<string, boolean> = { admin: false, manager: false, employee: false };
  claims[role] = true;
  await admin.auth().setCustomUserClaims(uid, claims);
  await admin.firestore().doc(`users/${uid}`).set({ role }, { merge: true });
  return { ok: true };
});

/** Admin: remote disable / enable employee */
export const setUserStatus = onCall({ region: REGION }, async (req: CallableReq) => {
  requireRole(req, "admin");
  const data = (req.data ?? {}) as Record<string, unknown>;
  const uid = String(data.uid ?? "");
  const status = String(data.status ?? "");
  if (!uid) throw new HttpsError("invalid-argument", "uid required");
  if (!["active", "disabled"].includes(status)) throw new HttpsError("invalid-argument", "invalid status");
  await admin.firestore().doc(`users/${uid}`).set({ status }, { merge: true });
  return { ok: true };
});

/** Admin: create employee user + profile */
export const createEmployee = onCall({ region: REGION }, async (req: CallableReq) => {
  requireRole(req, "admin");
  const data = (req.data ?? {}) as Record<string, unknown>;
  const email = String(data.email ?? "").trim();
  const password = String(data.password ?? "");
  const displayName = String(data.displayName ?? "").trim();
  const phone = String(data.phone ?? "").trim();
  const branchId = String(data.branchId ?? "");
  const salaryType = String(data.salaryType ?? "fixed");
  const baseSalary = Number(data.baseSalary ?? 0);
  const hourlyRate = data.hourlyRate != null ? Number(data.hourlyRate) : null;

  if (!email || !password || password.length < 6) throw new HttpsError("invalid-argument", "email/password invalid");
  if (!displayName) throw new HttpsError("invalid-argument", "displayName required");
  if (!branchId) throw new HttpsError("invalid-argument", "branchId required");
  if (!["fixed", "hourly"].includes(salaryType)) throw new HttpsError("invalid-argument", "salaryType invalid");

  const user = await admin.auth().createUser({ email, password, displayName });
  const uid = user.uid;
  const claims: Record<string, boolean> = { admin: false, manager: false, employee: true };
  await admin.auth().setCustomUserClaims(uid, claims);

  await admin.firestore().doc(`users/${uid}`).set({
    displayName,
    phone,
    role: "employee",
    branchId,
    status: "active",
    salaryType,
    baseSalary,
    hourlyRate,
    createdAt: admin.firestore.FieldValue.serverTimestamp()
  });

  return { ok: true, uid };
});

/** Admin: create manager */
export const createManager = onCall({ region: REGION }, async (req: CallableReq) => {
  requireRole(req, "admin");
  const data = (req.data ?? {}) as Record<string, unknown>;
  const email = String(data.email ?? "").trim();
  const password = String(data.password ?? "");
  const displayName = String(data.displayName ?? "").trim();
  const phone = String(data.phone ?? "").trim();
  const branchId = String(data.branchId ?? "");
  if (!email || !password || password.length < 6) throw new HttpsError("invalid-argument", "email/password invalid");
  if (!branchId) throw new HttpsError("invalid-argument", "branchId required");

  const user = await admin.auth().createUser({ email, password, displayName });
  const uid = user.uid;
  await admin.auth().setCustomUserClaims(uid, { admin: false, manager: true, employee: false });
  await admin.firestore().doc(`users/${uid}`).set({
    displayName,
    phone,
    role: "manager",
    branchId,
    status: "active",
    createdAt: admin.firestore.FieldValue.serverTimestamp()
  });
  return { ok: true, uid };
});

/** Admin: tenant settings (e.g. GitHub repo for in-app update check) */
export const upsertTenant = onCall({ region: REGION }, async (req: CallableReq) => {
  requireRole(req, "admin");
  const data = (req.data ?? {}) as Record<string, unknown>;
  const tenantId = String(data.tenantId ?? DEFAULT_TENANT_ID);
  const githubRepo = String(data.githubRepo ?? "").trim();
  const companyName = String(data.companyName ?? "Blaza Cafe & Restaurant").trim();
  const defaultGraceMinutes = Number(data.defaultGraceMinutes ?? 15);
  await admin
    .firestore()
    .doc(`tenants/${tenantId}`)
    .set(
      {
        companyName,
        githubRepo: githubRepo || null,
        defaultGraceMinutes,
        updatedAt: admin.firestore.FieldValue.serverTimestamp()
      },
      { merge: true }
    );
  return { ok: true, tenantId };
});

/** Admin: upsert branch */
export const upsertBranch = onCall({ region: REGION }, async (req: CallableReq) => {
  requireRole(req, "admin");
  const db = admin.firestore();
  const data = (req.data ?? {}) as Record<string, unknown>;
  const branchId = String(data.branchId ?? "").trim();
  const name = String(data.name ?? "").trim();
  const lat = Number(data.lat);
  const lng = Number(data.lng);
  const radiusMeters = Number(data.radiusMeters);
  const isActive = data.isActive !== false;
  const timezoneOffsetMinutes = Number(data.timezoneOffsetMinutes ?? 120);
  const workDayStartLocalMinutes = Number(data.workDayStartLocalMinutes ?? 600);
  const workDayEndLocalMinutes = Number(data.workDayEndLocalMinutes ?? 1020);
  const graceMinutes = Number(data.graceMinutes ?? 15);

  if (!name) throw new HttpsError("invalid-argument", "name required");
  if (!Number.isFinite(lat) || !Number.isFinite(lng)) throw new HttpsError("invalid-argument", "lat/lng invalid");
  if (!Number.isFinite(radiusMeters) || radiusMeters <= 0) throw new HttpsError("invalid-argument", "radiusMeters invalid");

  const ref = branchId ? db.doc(`branches/${branchId}`) : db.collection("branches").doc();
  await ref.set(
    {
      name,
      lat,
      lng,
      radiusMeters,
      isActive,
      timezoneOffsetMinutes,
      workDayStartLocalMinutes,
      workDayEndLocalMinutes,
      graceMinutes,
      updatedAt: admin.firestore.FieldValue.serverTimestamp()
    },
    { merge: true }
  );
  return { ok: true, branchId: ref.id };
});

/** Any signed-in user: save FCM token */
export const setMyFcmToken = onCall({ region: REGION }, async (req: CallableReq) => {
  const auth = requireAuth(req);
  const data = (req.data ?? {}) as Record<string, unknown>;
  const token = String(data.token ?? "").trim();
  if (!token) throw new HttpsError("invalid-argument", "token required");
  await admin
    .firestore()
    .doc(`users/${auth.uid}`)
    .set({ fcmTokens: admin.firestore.FieldValue.arrayUnion(token) }, { merge: true });
  return { ok: true };
});

/** Employee: submit attendance (online or offline_sync) */
export const submitAttendance = onCall({ region: REGION }, async (req: CallableReq) => {
  const auth = requireRole(req, "employee");
  const uid = auth.uid;
  await assertUserActive(uid);

  const data = (req.data ?? {}) as Record<string, unknown>;
  const type = String(data.type ?? "");
  const branchId = String(data.branchId ?? "");
  const lat = Number(data.lat);
  const lng = Number(data.lng);
  const accuracyM = Number(data.accuracyM ?? 0);
  const tsClientMs = Number(data.tsClientMs ?? 0);
  const source = String(data.source ?? "online");
  const clientRecordId = String(data.clientRecordId ?? "");
  const mockLocationEnabled = Boolean(data.mockLocationEnabled ?? false);

  if (!["checkin", "checkout"].includes(type)) throw new HttpsError("invalid-argument", "invalid type");
  if (!branchId) throw new HttpsError("invalid-argument", "branchId required");
  if (!Number.isFinite(lat) || !Number.isFinite(lng)) throw new HttpsError("invalid-argument", "invalid lat/lng");
  if (!clientRecordId) throw new HttpsError("invalid-argument", "clientRecordId required");
  if (!Number.isFinite(tsClientMs) || tsClientMs <= 0) throw new HttpsError("invalid-argument", "tsClientMs required");
  if (!["online", "offline_sync"].includes(source)) throw new HttpsError("invalid-argument", "invalid source");

  const db = admin.firestore();
  const branchSnap = await db.doc(`branches/${branchId}`).get();
  if (!branchSnap.exists) throw new HttpsError("failed-precondition", "Branch not found");
  if (branchSnap.get("isActive") === false) throw new HttpsError("failed-precondition", "Branch is inactive");

  const branchLat = Number(branchSnap.get("lat"));
  const branchLng = Number(branchSnap.get("lng"));
  const radiusMeters = Number(branchSnap.get("radiusMeters"));
  const tzOffset = Number(branchSnap.get("timezoneOffsetMinutes") ?? 120);
  const startMin = Number(branchSnap.get("workDayStartLocalMinutes") ?? 600);
  const endMin = Number(branchSnap.get("workDayEndLocalMinutes") ?? 1020);
  const grace = Number(branchSnap.get("graceMinutes") ?? 15);

  if (!Number.isFinite(branchLat) || !Number.isFinite(branchLng) || !Number.isFinite(radiusMeters)) {
    throw new HttpsError("failed-precondition", "Branch geo config missing");
  }

  const distanceM = haversineMeters({ lat, lng }, { lat: branchLat, lng: branchLng });
  const withinRadius = distanceM <= radiusMeters;

  const now = new Date();
  const tsServer = admin.firestore.Timestamp.fromDate(now);
  const tsClient = admin.firestore.Timestamp.fromMillis(tsClientMs);
  const clientDate = new Date(tsClientMs);

  const flags: Record<string, boolean> = {
    outsideRadius: !withinRadius,
    lowAccuracy: Number.isFinite(accuracyM) ? accuracyM > 80 : false,
    mockLocationEnabled: mockLocationEnabled === true
  };

  const offlineTooOld = source === "offline_sync" ? now.getTime() - tsClientMs > 6 * 60 * 60 * 1000 : false;
  if (source === "offline_sync") flags.tooOld = offlineTooOld;

  if (!withinRadius) throw new HttpsError("permission-denied", "Outside branch radius.");

  const recordRef = db.collection("attendanceRecords").doc();
  const idemRef = db.doc(`attendanceIdempotency/${uid}_${clientRecordId}`);
  const dayKey = dayId(uid, clientDate);
  const dayRef = db.doc(`attendanceDays/${dayKey}`);

  const localMin = localMinutesFromUtc(clientDate, tzOffset);

  type AttendanceDayDoc = {
    uid: string;
    date: any;
    status: string;
    branchId?: string;
    checkInTs?: any | null;
    checkOutTs?: any | null;
    workedMinutes?: number | null;
    lateMinutes?: number;
    earlyLeaveMinutes?: number;
    updatedAt?: any;
  };

  await db.runTransaction(async (tx: any) => {
    const idemSnap = await tx.get(idemRef);
    if (idemSnap.exists) {
      const existingRecordId = String(idemSnap.get("recordId"));
      throw new HttpsError("already-exists", "Duplicate clientRecordId", { recordId: existingRecordId });
    }

    tx.set(recordRef, {
      uid,
      branchId,
      type,
      tsClient,
      tsServer,
      lat,
      lng,
      accuracyM: Number.isFinite(accuracyM) ? accuracyM : null,
      source,
      flags,
      distanceM,
      clientRecordId
    });

    tx.set(idemRef, { uid, clientRecordId, recordId: recordRef.id, createdAt: tsServer });

    const daySnap = await tx.get(dayRef);
    const dateOnly = admin.firestore.Timestamp.fromDate(dateOnlyUTC(clientDate));

    const base: AttendanceDayDoc = daySnap.exists
      ? (daySnap.data() as AttendanceDayDoc)
      : { uid, date: dateOnly, status: "open" };

    const checkInTs = type === "checkin" ? tsClient : base.checkInTs ?? null;
    const checkOutTs = type === "checkout" ? tsClient : base.checkOutTs ?? null;

    let workedMinutes: number | null = null;
    if (checkInTs && checkOutTs) {
      const diffMs = checkOutTs.toMillis() - checkInTs.toMillis();
      workedMinutes = Math.max(0, Math.floor(diffMs / 60000));
    }

    let lateMinutes = base.lateMinutes ?? 0;
    let earlyLeaveMinutes = base.earlyLeaveMinutes ?? 0;

    if (type === "checkin") {
      if (localMin > startMin + grace) lateMinutes = localMin - startMin - grace;
      else lateMinutes = 0;
    }
    if (type === "checkout") {
      if (localMin < endMin - grace) earlyLeaveMinutes = endMin - grace - localMin;
      else earlyLeaveMinutes = 0;
    }

    tx.set(
      dayRef,
      {
        ...base,
        uid,
        date: dateOnly,
        branchId,
        checkInTs,
        checkOutTs,
        workedMinutes,
        lateMinutes,
        earlyLeaveMinutes,
        updatedAt: tsServer
      },
      { merge: true }
    );
  });

  return { ok: true, recordId: recordRef.id, distanceM, flags };
});

async function sendToUserTokens(uid: string, title: string, body: string, data?: Record<string, string>) {
  const snap = await admin.firestore().doc(`users/${uid}`).get();
  const tokens = (snap.get("fcmTokens") as string[] | undefined) ?? [];
  if (!tokens.length) return;
  const unique = [...new Set(tokens)];
  const res = await admin.messaging().sendEachForMulticast({
    tokens: unique,
    notification: { title, body },
    data: data ?? {}
  });
  logger.info("FCM send", { uid, success: res.successCount, failure: res.failureCount });
}

export const onAttendanceRecordCreated = onDocumentCreated(
  { document: "attendanceRecords/{recordId}", region: REGION },
  async (event: any) => {
    const data = event.data?.data();
    const uid = data?.uid as string | undefined;
    const type = data?.type as string | undefined;
    const flags = data?.flags as Record<string, boolean> | undefined;
    logger.info("attendanceRecords created", { recordId: event.params.recordId, uid, type });
    if (uid && type === "checkin" && flags?.lowAccuracy) {
      await sendToUserTokens(uid, "Attendance", "Check-in recorded with low GPS accuracy.");
    }
    if (uid && type === "checkin") {
      const ts = data?.tsClient as any | undefined;
      if (ts) {
        const d = ts.toDate();
        const key = dayId(uid, d);
        const day = await admin.firestore().doc(`attendanceDays/${key}`).get();
        const late = Number(day.get("lateMinutes") ?? 0);
        if (late > 0) await sendToUserTokens(uid, "Late arrival", `You were ${late} minutes late today.`);
      }
    }
  }
);

/** Admin: add adjustment (penalty / incentive) */
export const addAdjustment = onCall({ region: REGION }, async (req: CallableReq) => {
  requireRole(req, "admin");
  const data = (req.data ?? {}) as Record<string, unknown>;
  const uid = String(data.uid ?? "");
  const month = String(data.month ?? "");
  const kind = String(data.kind ?? "");
  const amount = Number(data.amount ?? 0);
  const reason = String(data.reason ?? "").trim();
  if (!uid || !month.match(/^\d{4}-\d{2}$/)) throw new HttpsError("invalid-argument", "uid/month invalid");
  if (!["penalty", "incentive"].includes(kind)) throw new HttpsError("invalid-argument", "kind invalid");
  if (!Number.isFinite(amount) || amount < 0) throw new HttpsError("invalid-argument", "amount invalid");

  const ref = admin.firestore().collection("adjustments").doc();
  await ref.set({
    uid,
    month,
    kind,
    amount,
    reason,
    createdBy: requireAuth(req).uid,
    createdAt: admin.firestore.FieldValue.serverTimestamp()
  });
  return { ok: true, id: ref.id };
});

/** Admin: upsert penalty rule */
export const upsertPenaltyRule = onCall({ region: REGION }, async (req: CallableReq) => {
  requireRole(req, "admin");
  const data = (req.data ?? {}) as Record<string, unknown>;
  const ruleId = String(data.ruleId ?? "").trim();
  const name = String(data.name ?? "").trim();
  const ruleType = String(data.type ?? "");
  const amount = Number(data.amount ?? 0);
  const enabled = data.enabled !== false;
  if (!name) throw new HttpsError("invalid-argument", "name required");
  if (!["late", "absent", "early_leave", "manual"].includes(ruleType)) throw new HttpsError("invalid-argument", "type invalid");

  const ref = ruleId ? admin.firestore().doc(`penaltyRules/${ruleId}`) : admin.firestore().collection("penaltyRules").doc();
  await ref.set({ name, type: ruleType, amount, enabled, updatedAt: admin.firestore.FieldValue.serverTimestamp() }, { merge: true });
  return { ok: true, ruleId: ref.id };
});

function monthBoundsUtc(month: string) {
  const [y, m] = month.split("-").map(Number);
  const start = new Date(Date.UTC(y, m - 1, 1, 0, 0, 0, 0));
  const end = new Date(Date.UTC(y, m, 1, 0, 0, 0, 0));
  return { start, end };
}

/** Admin: run payroll for month yyyy-MM */
export const runPayroll = onCall({ region: REGION }, async (req: CallableReq) => {
  const auth = requireRole(req, "admin");
  const data = (req.data ?? {}) as Record<string, unknown>;
  const month = String(data.month ?? "");
  const branchIdFilter = String(data.branchId ?? "").trim();
  if (!month.match(/^\d{4}-\d{2}$/)) throw new HttpsError("invalid-argument", "month must be yyyy-MM");

  const db = admin.firestore();
  const { start, end } = monthBoundsUtc(month);

  const usersSnap = await db.collection("users").where("role", "==", "employee").where("status", "==", "active").get();
  const rulesSnap = await db.collection("penaltyRules").where("enabled", "==", true).get();
  const rules = rulesSnap.docs.map((d: any) => ({
    id: d.id,
    ...(d.data() as { type?: string; amount?: number })
  }));

  const runRef = db.collection("payrollRuns").doc();
  await runRef.set({
    month,
    branchId: branchIdFilter || null,
    status: "running",
    generatedAt: admin.firestore.FieldValue.serverTimestamp(),
    generatedBy: auth.uid
  });

  const lateRule = rules.find((r: { type?: string; amount?: number }) => r.type === "late");
  const earlyRule = rules.find((r: { type?: string; amount?: number }) => r.type === "early_leave");
  const absentRule = rules.find((r: { type?: string; amount?: number }) => r.type === "absent");

  for (const doc of usersSnap.docs) {
    const uid = doc.id;
    const u = doc.data() as {
      branchId?: string;
      baseSalary?: number;
      salaryType?: string;
      hourlyRate?: number;
    };
    if (branchIdFilter && u.branchId !== branchIdFilter) continue;

    const grossFixed = Number(u.baseSalary ?? 0);
    let gross = grossFixed;

    if (u.salaryType === "hourly") {
      const daysSnap = await db
        .collection("attendanceDays")
        .where("uid", "==", uid)
        .where("date", ">=", admin.firestore.Timestamp.fromDate(start))
        .where("date", "<", admin.firestore.Timestamp.fromDate(end))
        .get();
      let minutes = 0;
      daysSnap.forEach((d: any) => {
        minutes += Number(d.get("workedMinutes") ?? 0);
      });
      const rate = Number(u.hourlyRate ?? 0);
      gross = (minutes / 60) * rate;
    }

    const daysSnap = await db
      .collection("attendanceDays")
      .where("uid", "==", uid)
      .where("date", ">=", admin.firestore.Timestamp.fromDate(start))
      .where("date", "<", admin.firestore.Timestamp.fromDate(end))
      .get();

    let autoPenalty = 0;
    daysSnap.forEach((d: any) => {
      const late = Number(d.get("lateMinutes") ?? 0);
      const early = Number(d.get("earlyLeaveMinutes") ?? 0);
      const st = String(d.get("status") ?? "");
      if (late > 0 && lateRule?.amount) autoPenalty += lateRule.amount;
      if (early > 0 && earlyRule?.amount) autoPenalty += earlyRule.amount;
      if (st === "absent" && absentRule?.amount) autoPenalty += absentRule.amount;
    });

    const adjSnap = await db.collection("adjustments").where("uid", "==", uid).where("month", "==", month).get();
    let penalties = autoPenalty;
    let incentives = 0;
    adjSnap.forEach((a: any) => {
      const k = a.get("kind");
      const amt = Number(a.get("amount") ?? 0);
      if (k === "penalty") penalties += amt;
      if (k === "incentive") incentives += amt;
    });

    const net = Math.max(0, gross - penalties + incentives);
    const payslipId = `${uid}_${month}`;
    await db.doc(`payslips/${payslipId}`).set({
      uid,
      month,
      gross,
      penaltiesTotal: penalties,
      incentivesTotal: incentives,
      net,
      payrollRunId: runRef.id,
      updatedAt: admin.firestore.FieldValue.serverTimestamp()
    });

    await generateAndUploadPayslipPdf(uid, month, {
      displayName: String(doc.get("displayName") ?? ""),
      gross,
      penalties,
      incentives,
      net
    });
  }

  await runRef.set({ status: "completed" }, { merge: true });

  for (const doc of usersSnap.docs) {
    const uid = doc.id;
    const b = doc.get("branchId") as string | undefined;
    if (branchIdFilter && b !== branchIdFilter) continue;
    await sendToUserTokens(uid, "Payslip ready", `Your payslip for ${month} is available.`);
  }

  return { ok: true, payrollRunId: runRef.id };
});

async function generateAndUploadPayslipPdf(
  uid: string,
  month: string,
  summary: { displayName: string; gross: number; penalties: number; incentives: number; net: number }
) {
  const pdfDoc = await PDFDocument.create();
  const page = pdfDoc.addPage([595.28, 841.89]);
  const font = await pdfDoc.embedFont(StandardFonts.Helvetica);
  const title = "Blaza Cafe & Restaurant — Payslip";
  const lines = [
    title,
    "",
    `Employee: ${summary.displayName}`,
    `Month: ${month}`,
    "",
    `Gross: ${summary.gross.toFixed(2)}`,
    `Penalties: ${summary.penalties.toFixed(2)}`,
    `Incentives: ${summary.incentives.toFixed(2)}`,
    `Net: ${summary.net.toFixed(2)}`
  ];
  let y = 800;
  for (const line of lines) {
    page.drawText(line, { x: 50, y, size: line === title ? 16 : 12, font, color: rgb(0, 0, 0) });
    y -= 22;
  }
  const pdfBytes = await pdfDoc.save();
  const bucket = admin.storage().bucket();
  const path = `payslips/${DEFAULT_TENANT_ID}/${uid}/${month}.pdf`;
  const file = bucket.file(path);
  await file.save(Buffer.from(pdfBytes), { contentType: "application/pdf", resumable: false, metadata: { cacheControl: "private" } });
  await admin.firestore().doc(`payslips/${uid}_${month}`).set({ pdfStoragePath: path }, { merge: true });
}

/** Signed URL for payslip PDF (short-lived) */
export const getPayslipDownloadUrl = onCall({ region: REGION }, async (req: CallableReq) => {
  const auth = requireAuth(req);
  const data = (req.data ?? {}) as Record<string, unknown>;
  const uid = String(data.uid ?? auth.uid);
  const month = String(data.month ?? "");
  if (!month.match(/^\d{4}-\d{2}$/)) throw new HttpsError("invalid-argument", "month invalid");

  const isAdmin = auth.token?.admin === true;
  const isManager = auth.token?.manager === true;
  const isEmployee = auth.token?.employee === true;

  if (isEmployee && uid !== auth.uid) throw new HttpsError("permission-denied", "Not your payslip");

  if (isManager) {
    const mgr = await admin.firestore().doc(`users/${auth.uid}`).get();
    const emp = await admin.firestore().doc(`users/${uid}`).get();
    if (mgr.get("branchId") !== emp.get("branchId")) throw new HttpsError("permission-denied", "Branch mismatch");
  }

  if (!isAdmin && !isManager && !isEmployee) throw new HttpsError("permission-denied", "No access");

  const path = `payslips/${DEFAULT_TENANT_ID}/${uid}/${month}.pdf`;
  const file = admin.storage().bucket().file(path);
  const [exists] = await file.exists();
  if (!exists) throw new HttpsError("not-found", "PDF not generated yet");

  const [url] = await file.getSignedUrl({ action: "read", expires: Date.now() + 60 * 60 * 1000 });
  return { url };
});

/** Proxy GitHub latest release (optional; avoids client rate limits) */
export const getLatestGitHubRelease = onCall({ region: REGION }, async (req: CallableReq) => {
  requireAuth(req);
  const data = (req.data ?? {}) as Record<string, unknown>;
  const repo = String(data.repo ?? process.env.GITHUB_REPO ?? "").trim();
  if (!repo || !repo.includes("/")) throw new HttpsError("failed-precondition", "Set GITHUB_REPO env or pass repo owner/name");

  const token = process.env.GITHUB_TOKEN;
  const headers: Record<string, string> = { Accept: "application/vnd.github+json", "User-Agent": "BlazaStaffApp" };
  if (token) headers.Authorization = `Bearer ${token}`;

  const res = await fetch(`https://api.github.com/repos/${repo}/releases/latest`, { headers });
  if (!res.ok) throw new HttpsError("internal", `GitHub API error: ${res.status}`);
  const json = (await res.json()) as {
    tag_name?: string;
    body?: string;
    html_url?: string;
    assets?: { name?: string; browser_download_url?: string }[];
  };
  const tagName = String(json.tag_name ?? "");
  const apkAsset = json.assets?.find((a) => (a.name ?? "").toLowerCase().endsWith(".apk"));
  return {
    tagName,
    body: json.body ?? "",
    releaseUrl: json.html_url ?? "",
    apkDownloadUrl: apkAsset?.browser_download_url ?? ""
  };
});

/** Scheduled shift reminder (UTC 06:00) — tune in Cloud Scheduler if needed */
export const scheduledShiftReminder = onSchedule({ schedule: "0 6 * * *", timeZone: "Etc/UTC", region: REGION }, async () => {
  const db = admin.firestore();
  const users = await db.collection("users").where("role", "==", "employee").where("status", "==", "active").get();
  for (const d of users.docs) {
    await sendToUserTokens(d.id, "Shift reminder", "Remember to check in when you arrive at your branch.");
  }
});
