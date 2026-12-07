const { initializeApp } = require("firebase-admin/app");
const { getFirestore, FieldValue } = require("firebase-admin/firestore");
const { getMessaging } = require("firebase-admin/messaging");
const { setGlobalOptions, logger } = require("firebase-functions/v2");
const { onDocumentCreated, onDocumentUpdated } = require("firebase-functions/v2/firestore");
const { onSchedule } = require("firebase-functions/v2/scheduler");
const { defineString } = require("firebase-functions/params");

const L = require("./logic");

initializeApp();
const db = getFirestore();

// Region muss zur Firestore-Datenbank passen (Standard: Frankfurt).
setGlobalOptions({ region: "europe-west3", maxInstances: 3 });

const NTFY_SERVER = defineString("NTFY_SERVER", { default: "https://ntfy.sh" });

function appUrl() {
  const project = process.env.GCLOUD_PROJECT || process.env.GCP_PROJECT;
  return project ? `https://${project}.web.app` : undefined;
}

async function loadFamily(fid) {
  const [famSnap, memSnap] = await Promise.all([
    db.collection("families").doc(fid).get(),
    db.collection("families").doc(fid).collection("members").get(),
  ]);
  const members = memSnap.docs.map((d) => ({ uid: d.id, ref: d.ref, ...d.data() }));
  return { family: famSnap.data() || {}, members };
}

async function sendFcm(members, msg, checkinId) {
  const tasks = [];
  for (const m of members) {
    const android = m.androidTokens || [];
    const web = m.webTokens || [];
    if (android.length) {
      tasks.push(
        getMessaging()
          .sendEachForMulticast({
            tokens: android,
            data: {
              type: msg.type,
              title: msg.title,
              body: msg.body,
              alarm: msg.alarm ? "1" : "0",
              checkinId: checkinId || "",
            },
            android: { priority: "high", ttl: 60 * 60 * 1000 },
          })
          .then((r) => cleanup(m, "androidTokens", android, r)),
      );
    }
    if (web.length && msg.type !== "stop") {
      tasks.push(
        getMessaging()
          .sendEachForMulticast({
            tokens: web,
            notification: { title: msg.title, body: msg.body },
            webpush: {
              headers: { Urgency: msg.alarm ? "high" : "normal" },
              notification: { requireInteraction: !!msg.alarm },
              fcmOptions: appUrl() ? { link: appUrl() } : undefined,
            },
          })
          .then((r) => cleanup(m, "webTokens", web, r)),
      );
    }
  }
  await Promise.allSettled(tasks);
}

async function cleanup(member, field, tokens, res) {
  const dead = [];
  res.responses.forEach((r, i) => {
    const code = r.error && r.error.code;
    if (code === "messaging/registration-token-not-registered" ||
        code === "messaging/invalid-registration-token") {
      dead.push(tokens[i]);
    }
  });
  if (dead.length) {
    await member.ref.update({ [field]: FieldValue.arrayRemove(...dead) });
  }
}

async function sendNtfy(topic, msg, checkin) {
  if (!topic || msg.type === "stop") return;
  const actions = [];
  const map = L.mapsUrl(checkin);
  if (map) actions.push({ action: "view", label: "Karte", url: map });
  if (appUrl()) actions.push({ action: "view", label: "App öffnen", url: appUrl() });
  const tags = { escalated: ["rotating_light"], sos: ["sos"], due: ["alarm_clock"],
    done: ["white_check_mark"], checkin: ["walking"], handled: ["point_right"] }[msg.type];
  try {
    const res = await fetch(NTFY_SERVER.value(), {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        topic,
        title: msg.title,
        message: msg.body,
        priority: msg.priority || 3,
        tags,
        click: map || appUrl(),
        actions,
      }),
    });
    if (!res.ok) logger.warn("ntfy", res.status, await res.text());
  } catch (e) {
    logger.warn("ntfy failed", e);
  }
}

async function deliver(fid, checkinId, checkin, messages) {
  if (!messages.length) return;
  const { family, members } = await loadFamily(fid);
  for (const msg of messages) {
    let targets;
    if (msg.to === "traveler") {
      targets = members.filter((m) => m.uid === checkin.travelerUid);
    } else if (msg.to === "childrenExcept") {
      targets = members.filter((m) => m.role === "child" && m.uid !== msg.except);
    } else if (msg.to === "childrenUnacked") {
      const acks = checkin.acks || {};
      targets = members.filter((m) => m.role === "child" && !acks[m.uid]);
    } else {
      targets = members.filter((m) => m.role === "child");
    }
    await sendFcm(targets, msg, checkinId);
    if (msg.to !== "traveler" && msg.to !== "childrenUnacked") {
      await sendNtfy(family.ntfyTopic, msg, checkin);
    }
  }
}

exports.onCheckinCreated = onDocumentCreated(
  "families/{fid}/checkins/{cid}",
  async (event) => {
    const after = event.data && event.data.data();
    if (!after) return;
    const msgs = L.messagesForChange(null, after);
    await deliver(event.params.fid, event.params.cid, after, msgs);
  },
);

exports.onCheckinUpdated = onDocumentUpdated(
  "families/{fid}/checkins/{cid}",
  async (event) => {
    const before = event.data.before.data();
    const after = event.data.after.data();
    await deliver(event.params.fid, event.params.cid, after,
      L.messagesForChange(before, after));
  },
);

// Server-Timer: läuft jede Minute, auch wenn Mamas Handy aus ist.
exports.tick = onSchedule(
  { schedule: "every 1 minutes", timeZone: "Europe/Vienna", retryCount: 0 },
  async () => {
    const now = new Date();
    const snap = await db.collectionGroup("checkins")
      .where("status", "in", ["active", "due", "escalated", "sos"])
      .get();
    for (const doc of snap.docs) {
      const c = doc.data();
      const d = L.tickDecision(c, now);
      if (!d) continue;
      await doc.ref.update(d.update);
      const fid = doc.ref.parent.parent.id;
      if (d.remind) {
        await deliver(fid, doc.id, c, [{
          to: "childrenUnacked", type: "remind", priority: 4, alarm: false,
          title: `🔔 Erinnerung: ${c.travelerName || "Mama"} ist unterwegs`,
          body: "Bitte kurz mit „Gesehen“ bestätigen.",
        }]);
      }
      if (d.reescalate) {
        const a = L.activity(c.activity);
        await deliver(fid, doc.id, c, [{
          to: "children", type: "escalated", priority: 5, alarm: true,
          title: `🚨 NOCH IMMER: ${c.travelerName || "Mama"} braucht Hilfe!`,
          body: `${a.label}. Niemand hat „Ich kümmere mich“ gedrückt. ${L.locationText(c)}`,
        }]);
      }
    }
  },
);
