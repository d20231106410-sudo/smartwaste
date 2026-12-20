const { onDocumentCreated } = require("firebase-functions/v2/firestore");
const { onRequest } = require("firebase-functions/v2/https");
const { onSchedule } = require("firebase-functions/v2/scheduler");
const { setGlobalOptions } = require("firebase-functions/v2");
const { defineSecret } = require("firebase-functions/params");
const admin = require("firebase-admin");
const nodemailer = require("nodemailer");
const crypto = require("crypto");

admin.initializeApp();
const db = admin.firestore();
const { FieldValue, Timestamp } = admin.firestore;

const REGION = "asia-southeast1";
setGlobalOptions({ region: REGION, maxInstances: 5 });

// Simpan guna: firebase functions:secrets:set GMAIL_USER
const GMAIL_USER = defineSecret("GMAIL_USER");
const GMAIL_APP_PASSWORD = defineSecret("GMAIL_APP_PASSWORD");

//  Tetapan (boleh ubah) 
const CONFIG = {
  maxReportsPerDay: 3, // had report sehari setiap user
  maxGpsAccuracyM: 50, // GPS mesti tepat <= 50 meter
  duplicateRadiusM: 100, // report sama dalam 100m
  duplicateWindowHours: 48, //.dalam 48 jam = duplicate
  rewardPoints: 50, // points untuk report yang SAH
  fakeLimit: 3, // 3 kali palsu = sekat dari report
  tokenValidDays: 14, // butang dalam email sah 14 hari
  maxImageBytes: 5 * 1024 * 1024,
};

const ISSUE_LABELS = {
  illegal_dumping: "Pembuangan Sampah Haram",
  overflowing_bin: "Tong Sampah Melimpah",
  missed_collection: "Sampah Tidak Dikutip",
  open_burning: "Pembakaran Sampah Terbuka",
  clogged_drain: "Longkang Tersumbat Sampah",
  other: "Lain-lain Isu Sampah",
};

function projectId() {
  if (process.env.GCLOUD_PROJECT) return process.env.GCLOUD_PROJECT;
  try {
    return JSON.parse(process.env.FIREBASE_CONFIG || "{}").projectId;
  } catch (_) {
    return "";
  }
}

function actionBaseUrl() {
  return `https://${REGION}-${projectId()}.cloudfunctions.net/reportAction`;
}

function sha256(text) {
  return crypto.createHash("sha256").update(text).digest("hex");
}

function safeEqual(a, b) {
  const x = Buffer.from(String(a));
  const y = Buffer.from(String(b));
  return x.length === y.length && crypto.timingSafeEqual(x, y);
}

// Elak HTML injection dalam email (input user)
function esc(value) {
  return String(value ?? "")
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;")
    .replace(/'/g, "&#39;");
}

function inMalaysia(lat, lng) {
  return lat >= 0.8 && lat <= 7.5 && lng >= 99.5 && lng <= 119.5;
}

// Jarak antara 2 titik GPS (meter)
function distanceM(lat1, lng1, lat2, lng2) {
  const R = 6371000;
  const toRad = (d) => (d * Math.PI) / 180;
  const dLat = toRad(lat2 - lat1);
  const dLng = toRad(lng2 - lng1);
  const a =
    Math.sin(dLat / 2) ** 2 +
    Math.cos(toRad(lat1)) * Math.cos(toRad(lat2)) * Math.sin(dLng / 2) ** 2;
  return 2 * R * Math.asin(Math.sqrt(a));
}

function mailer() {
  return nodemailer.createTransport({
    service: "gmail",
    auth: { user: GMAIL_USER.value(), pass: GMAIL_APP_PASSWORD.value() },
  });
}

// Pilih pihak berkenaan ikut jenis isu (collection: authorities)
async function pickAuthority(issueType) {
  const snap = await db.collection("authorities").where("active", "==", true).get();
  const list = snap.docs.map((d) => d.data());
  return (
    list.find((a) => Array.isArray(a.issueTypes) && a.issueTypes.includes(issueType)) ||
    list.find((a) => a.isDefault === true) ||
    null
  );
}

exports.onReportCreated = onDocumentCreated(
  { document: "reports/{reportId}", secrets: [GMAIL_USER, GMAIL_APP_PASSWORD] },
  async (event) => {
    const snap = event.data;
    if (!snap) return;

    const reportId = event.params.reportId;
    const r = snap.data();
    const ref = snap.ref;

    if (r.status !== "pending_check") return;

    const reject = (reason) =>
      ref.update({
        status: "rejected",
        rejectReason: reason,
        checkedAt: FieldValue.serverTimestamp(),
      });

    try {
    
      const authUser = await admin.auth().getUser(r.userId);
      if (!authUser.emailVerified) return reject("Email is not verified.");
      if ((authUser.email || "").toLowerCase() !== String(r.reporterEmail).toLowerCase()) {
        return reject("Reporter email does not match the account.");
      }

      const userSnap = await db.collection("users").doc(r.userId).get();
      const u = userSnap.data() || {};
      if (u.reportBanned === true) {
        return reject("Your account is blocked from reporting due to fake reports.");
      }

      const dayAgo = Date.now() - 24 * 3600 * 1000;
      const mine = await db.collection("reports").where("userId", "==", r.userId).get();
      const todayCount = mine.docs.filter((d) => {
        if (d.id === reportId) return false;
        const t = d.get("createdAt");
        return t && t.toMillis() >= dayAgo && d.get("status") !== "rejected";
      }).length;
      if (todayCount >= CONFIG.maxReportsPerDay) {
        return reject(`Daily limit reached (${CONFIG.maxReportsPerDay} reports per day).`);
      }

      if (r.isMocked === true) return reject("Fake GPS location detected.");
      if (typeof r.lat !== "number" || typeof r.lng !== "number" || !inMalaysia(r.lat, r.lng)) {
        return reject("Location must be in Malaysia.");
      }
      if (typeof r.accuracy !== "number" || r.accuracy > CONFIG.maxGpsAccuracyM) {
        return reject("GPS location is not accurate enough.");
      }

      const expectedPath = `reports/${r.userId}/${reportId}.jpg`;
      if (r.imagePath !== expectedPath) return reject("Invalid photo.");

      const file = admin.storage().bucket().file(expectedPath);
      const [exists] = await file.exists();
      if (!exists) return reject("Photo not found.");

      const [meta] = await file.getMetadata();
      if (
        !String(meta.contentType || "").startsWith("image/") ||
        Number(meta.size) > CONFIG.maxImageBytes
      ) {
        return reject("Invalid photo file.");
      }

      const [photo] = await file.download();
      const photoHash = sha256(photo);
      try {

        await db.collection("report_hashes").doc(photoHash).create({
          reportId,
          userId: r.userId,
          createdAt: FieldValue.serverTimestamp(),
        });
      } catch (_) {
        return reject("This photo was already used in another report.");
      }

      const windowStart = Timestamp.fromMillis(
        Date.now() - CONFIG.duplicateWindowHours * 3600 * 1000,
      );
      const recent = await db.collection("reports").where("createdAt", ">=", windowStart).get();
      const dup = recent.docs.find(
        (d) =>
          d.id !== reportId &&
          ["sent", "verified"].includes(d.get("status")) &&
          d.get("issueType") === r.issueType &&
          distanceM(r.lat, r.lng, d.get("lat"), d.get("lng")) <= CONFIG.duplicateRadiusM,
      );
      if (dup) {
        await dup.ref.update({ confirmCount: FieldValue.increment(1) });
        return ref.update({
          status: "duplicate",
          duplicateOf: dup.id,
          rejectReason: "This issue was already reported nearby. Your report was added as a confirmation.",
          checkedAt: FieldValue.serverTimestamp(),
        });
      }

      const authority = await pickAuthority(r.issueType);
      if (!authority || !authority.email) {
        return ref.update({
          status: "error",
          rejectReason: "No authority email is set up yet. Please try again later.",
        });
      }

      const token = crypto.randomBytes(32).toString("hex");
      await db.collection("report_tokens").doc(reportId).set({
        hash: sha256(token),
        used: false,
        expiresAt: Timestamp.fromMillis(Date.now() + CONFIG.tokenValidDays * 86400000),
      });

      const shortId = reportId.slice(0, 8).toUpperCase();
      const issueLabel = ISSUE_LABELS[r.issueType] || ISSUE_LABELS.other;
      const mapsUrl = `https://www.google.com/maps?q=${r.lat},${r.lng}`;
      const base = actionBaseUrl();
      const q = `id=${encodeURIComponent(reportId)}&token=${token}`;
      const validUrl = `${base}?${q}&action=valid`;
      const fakeUrl = `${base}?${q}&action=fake`;
      const createdAt = r.createdAt ? r.createdAt.toDate() : new Date();
      const dateText = createdAt.toLocaleString("ms-MY", { timeZone: "Asia/Kuala_Lumpur" });

      const aiText =
        r.aiCategory && r.aiConfidence > 0
          ? `${esc(r.aiCategory)} (${(r.aiConfidence * 100).toFixed(1)}%)`
          : "Tidak tersedia";

      const html = `
<div style="font-family:Arial,sans-serif;max-width:620px;margin:auto;color:#20352B">
  <div style="background:#07875B;color:#fff;padding:18px 22px;border-radius:12px 12px 0 0">
    <h2 style="margin:0">Laporan Isu Sampah #${shortId}</h2>
    <p style="margin:6px 0 0">Dihantar melalui aplikasi SmartWaste</p>
  </div>
  <div style="border:1px solid #DDE8E2;border-top:none;padding:22px;border-radius:0 0 12px 12px">
    <p>Tuan/Puan <b>${esc(authority.name)}</b>,</p>
    <p>Seorang pengguna berdaftar (email telah disahkan) melaporkan isu berikut:</p>
    <table style="width:100%;border-collapse:collapse;font-size:14px">
      <tr><td style="padding:6px 0;width:150px"><b>Jenis isu</b></td><td>${esc(issueLabel)}</td></tr>
      <tr><td style="padding:6px 0"><b>Keterangan</b></td><td>${esc(r.description)}</td></tr>
      <tr><td style="padding:6px 0"><b>Penanda lokasi</b></td><td>${esc(r.locationNote || "-")}</td></tr>
      <tr><td style="padding:6px 0"><b>Koordinat GPS</b></td><td><a href="${mapsUrl}">${r.lat.toFixed(6)}, ${r.lng.toFixed(6)}</a> (±${Math.round(r.accuracy)}m)</td></tr>
      <tr><td style="padding:6px 0"><b>Tarikh &amp; masa</b></td><td>${esc(dateText)}</td></tr>
      <tr><td style="padding:6px 0"><b>Pelapor</b></td><td>${esc(r.reporterName)} &lt;${esc(r.reporterEmail)}&gt;</td></tr>
      <tr><td style="padding:6px 0"><b>Semakan AI</b></td><td>${aiText}</td></tr>
    </table>
    <p style="margin:18px 0 6px"><b>Gambar (diambil secara langsung dari kamera):</b></p>
    <img src="cid:reportphoto" style="max-width:100%;border-radius:10px" alt="Gambar laporan">
    <p style="margin:22px 0 10px">Selepas semakan, sila sahkan status laporan ini:</p>
    <a href="${validUrl}" style="display:inline-block;background:#07875B;color:#fff;padding:12px 20px;border-radius:8px;text-decoration:none;font-weight:bold;margin:0 8px 8px 0">✅ Laporan SAH</a>
    <a href="${fakeUrl}" style="display:inline-block;background:#DC2626;color:#fff;padding:12px 20px;border-radius:8px;text-decoration:none;font-weight:bold;margin:0 0 8px 0">❌ Laporan PALSU</a>
    <p style="font-size:12px;color:#6B7B73;margin-top:16px">
      Anda boleh membalas email ini untuk menghubungi pelapor secara terus.
      Butang di atas sah selama ${CONFIG.tokenValidDays} hari dan hanya boleh digunakan sekali.
    </p>
  </div>
</div>`;

      const transporter = mailer();
      await transporter.sendMail({
        from: `"SmartWaste Report" <${GMAIL_USER.value()}>`,
        to: authority.email,
        replyTo: `"${String(r.reporterName).replace(/"/g, "")}" <${r.reporterEmail}>`,
        subject: `[SmartWaste] ${issueLabel} - Laporan #${shortId}`,
        html,
        attachments: [{ filename: `laporan-${shortId}.jpg`, content: photo, cid: "reportphoto" }],
      });

      await transporter.sendMail({
        from: `"SmartWaste" <${GMAIL_USER.value()}>`,
        to: r.reporterEmail,
        subject: `Laporan #${shortId} anda telah dihantar`,
        html: `
<div style="font-family:Arial,sans-serif;max-width:560px;margin:auto;color:#20352B">
  <h3 style="color:#07875B">Terima kasih, ${esc(r.reporterName)}!</h3>
  <p>Laporan <b>${esc(issueLabel)}</b> (#${shortId}) telah dihantar kepada <b>${esc(authority.name)}</b>.</p>
  <p>Anda akan menerima <b>${CONFIG.rewardPoints} points</b> apabila pihak berkenaan mengesahkan laporan ini sebagai SAH.
  Semak status dalam aplikasi: <i>My Reports</i>.</p>
  <p style="font-size:12px;color:#6B7B73">Laporan palsu boleh menyebabkan akaun anda disekat daripada membuat laporan.</p>
</div>`,
      });

      await ref.update({
        status: "sent",
        sentTo: authority.name,
        sentAt: FieldValue.serverTimestamp(),
        checkedAt: FieldValue.serverTimestamp(),
      });
    } catch (err) {
      console.error("onReportCreated error", reportId, err);
      await ref.update({
        status: "error",
        rejectReason: "Server error. Please try again later.",
      });
    }
  },
);

function page(title, body, color = "#07875B") {
  return `<!DOCTYPE html><html><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>${esc(title)}</title></head>
<body style="font-family:Arial,sans-serif;background:#F7FAF8;margin:0;padding:24px">
<div style="max-width:520px;margin:40px auto;background:#fff;border:1px solid #DDE8E2;border-radius:14px;padding:28px">
<h2 style="color:${color};margin-top:0">${esc(title)}</h2>${body}
<p style="font-size:12px;color:#6B7B73;margin-top:24px">SmartWaste Report System</p>
</div></body></html>`;
}

exports.reportAction = onRequest(async (req, res) => {
  const src = req.method === "POST" ? req.body || {} : req.query || {};
  const id = String(src.id || "");
  const token = String(src.token || "");
  const action = String(src.action || "");

  if (!id || !token || !["valid", "fake"].includes(action)) {
    res.status(400).send(page("Pautan tidak sah", "<p>Pautan ini tidak lengkap.</p>", "#DC2626"));
    return;
  }

  const tokRef = db.collection("report_tokens").doc(id);
  const repRef = db.collection("reports").doc(id);
  const tok = await tokRef.get();

  if (!tok.exists || !safeEqual(tok.get("hash"), sha256(token))) {
    res.status(403).send(page("Pautan tidak sah", "<p>Pautan ini tidak sah.</p>", "#DC2626"));
    return;
  }
  if (tok.get("used")) {
    res.send(page("Sudah direkodkan", "<p>Keputusan untuk laporan ini telah direkodkan sebelum ini. Terima kasih.</p>"));
    return;
  }
  if (tok.get("expiresAt").toMillis() < Date.now()) {
    res.send(page("Pautan tamat tempoh", "<p>Pautan ini telah tamat tempoh.</p>", "#D97706"));
    return;
  }

  const rep = await repRef.get();
  const shortId = id.slice(0, 8).toUpperCase();
  const issueLabel = ISSUE_LABELS[rep.get("issueType")] || ISSUE_LABELS.other;

  if (req.method === "GET") {
    const isValid = action === "valid";
    const color = isValid ? "#07875B" : "#DC2626";
    res.send(
      page(
        isValid ? "Sahkan laporan sebagai SAH?" : "Tandakan laporan sebagai PALSU?",
        `<p>Laporan <b>#${shortId}</b> – ${esc(issueLabel)}</p>
         <p>${esc(rep.get("description"))}</p>
         <form method="POST">
           <input type="hidden" name="id" value="${esc(id)}">
           <input type="hidden" name="token" value="${esc(token)}">
           <input type="hidden" name="action" value="${esc(action)}">
           <button type="submit" style="background:${color};color:#fff;border:none;padding:12px 22px;border-radius:8px;font-size:15px;font-weight:bold;cursor:pointer">
             ${isValid ? "Ya, laporan ini SAH" : "Ya, laporan ini PALSU"}
           </button>
         </form>`,
        color,
      ),
    );
    return;
  }

  if (req.method !== "POST") {
    res.status(405).send("Method not allowed");
    return;
  }

  try {
    await db.runTransaction(async (tx) => {
      // Semua READ dulu
      const t = await tx.get(tokRef);
      const report = await tx.get(repRef);
      if (t.get("used")) throw new Error("USED");
      if (!report.exists) throw new Error("NO_REPORT");

      const uid = report.get("userId");
      const userRef = db.collection("users").doc(uid);
      const user = await tx.get(userRef);
      const now = FieldValue.serverTimestamp();

      // Lepas tu baru WRITE
      tx.update(tokRef, { used: true, usedAt: now, action });

      if (action === "valid") {
        tx.update(repRef, {
          status: "verified",
          verifiedAt: now,
          rewardPoints: CONFIG.rewardPoints,
        });
        tx.set(
          userRef,
          {
            points: FieldValue.increment(CONFIG.rewardPoints),
            verifiedReports: FieldValue.increment(1),
          },
          { merge: true },
        );
        tx.set(userRef.collection("rewards").doc(id), {
          points: CONFIG.rewardPoints,
          reason: `Verified report: ${issueLabel}`,
          reportId: id,
          createdAt: now,
        });
      } else {
        const fakeCount = ((user.data() || {}).fakeCount || 0) + 1;
        tx.update(repRef, { status: "fake", markedFakeAt: now });
        tx.set(
          userRef,
          { fakeCount, reportBanned: fakeCount >= CONFIG.fakeLimit },
          { merge: true },
        );
      }
    });

    res.send(
      action === "valid"
        ? page("Terima kasih!", `<p>Laporan #${shortId} telah disahkan sebagai <b>SAH</b>. Pelapor akan menerima ganjaran.</p>`)
        : page("Direkodkan", `<p>Laporan #${shortId} telah ditandakan sebagai <b>PALSU</b>. Pelapor akan menerima amaran.</p>`, "#DC2626"),
    );
  } catch (err) {
    if (err.message === "USED") {
      res.send(page("Sudah direkodkan", "<p>Keputusan untuk laporan ini telah direkodkan sebelum ini.</p>"));
      return;
    }
    console.error("reportAction error", id, err);
    res.status(500).send(page("Ralat", "<p>Sila cuba lagi sebentar.</p>", "#DC2626"));
  }
});

exports.expireOldReports = onSchedule(
  { schedule: "every day 03:00", timeZone: "Asia/Kuala_Lumpur" },
  async () => {
    const cutoff = Date.now() - CONFIG.tokenValidDays * 86400000;
    const snap = await db.collection("reports").where("status", "==", "sent").get();
    const batch = db.batch();
    let n = 0;
    snap.docs.forEach((d) => {
      const sentAt = d.get("sentAt");
      if (sentAt && sentAt.toMillis() < cutoff) {
        batch.update(d.ref, { status: "expired" });
        n++;
      }
    });
    if (n > 0) await batch.commit();
    console.log(`Expired ${n} reports`);
  },
);
