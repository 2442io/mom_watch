// Reine Logik (ohne Firebase), damit sie getestet werden kann.

const ESCALATE_AFTER_MIN = 5; // so lange hat Mama Zeit, den Alarm zu bestätigen
const REMIND_UNACKED_MIN = 5; // Erinnerung an Kinder, die nicht bestätigt haben
const REESCALATE_AFTER_MIN = 10; // zweiter Alarm, wenn sich niemand kümmert

const ACTIVITIES = {
  garten: ["Garten", "🌷"],
  einkaufen: ["Einkaufen", "🛒"],
  spazieren: ["Spazieren", "🚶‍♀️"],
  arzt: ["Arzt", "🩺"],
  besuch: ["Besuch", "☕"],
  sonstiges: ["Unterwegs", "📍"],
};

function activity(key) {
  const [label, emoji] = ACTIVITIES[key] || ACTIVITIES.sonstiges;
  return { label, emoji };
}

function hhmm(date) {
  return new Intl.DateTimeFormat("de-AT", {
    timeZone: "Europe/Vienna",
    hour: "2-digit",
    minute: "2-digit",
  }).format(date);
}

function toDate(v) {
  if (!v) return null;
  if (v instanceof Date) return v;
  if (typeof v.toDate === "function") return v.toDate();
  return new Date(v);
}

function mapsUrl(c) {
  const l = c.location;
  if (!l || l.lat == null || l.lng == null) return null;
  return `https://www.google.com/maps/search/?api=1&query=${l.lat},${l.lng}`;
}

function locationText(c) {
  const url = mapsUrl(c);
  if (!url) return "Kein Standort verfügbar.";
  const at = toDate(c.location.at);
  return `Standort${at ? " von " + hhmm(at) : ""}: ${url}`;
}

/**
 * Was soll der minütliche Timer mit diesem Check-in tun?
 * Gibt ein Update-Objekt (Felder) oder null zurück, plus optional "remind".
 */
function tickDecision(c, now) {
  const deadline = toDate(c.deadline);
  const startedAt = toDate(c.startedAt);
  const dueAt = toDate(c.dueAt);
  const escalatedAt = toDate(c.escalatedAt);

  if (c.status === "active") {
    if (deadline && deadline <= now) {
      return { update: { status: "due", dueAt: now } };
    }
    if (!c.reminderSent && startedAt &&
        now - startedAt >= REMIND_UNACKED_MIN * 60000) {
      return { update: { reminderSent: true }, remind: true };
    }
    return null;
  }
  if (c.status === "due") {
    const since = dueAt || deadline;
    if (since && now - since >= ESCALATE_AFTER_MIN * 60000) {
      return { update: { status: "escalated", escalatedAt: now } };
    }
    return null;
  }
  if (c.status === "escalated" || c.status === "sos") {
    const since = escalatedAt || toDate(c.sosAt);
    if (!c.handledBy && !c.reescalated && since &&
        now - since >= REESCALATE_AFTER_MIN * 60000) {
      return { update: { reescalated: true }, reescalate: true };
    }
  }
  return null;
}

/**
 * Welche Nachrichten sollen bei einer Änderung verschickt werden?
 * before = null bei neuem Dokument.
 * Ergebnis: Liste von { to: 'children'|'traveler'|'childrenExcept', except?, type, title, body, alarm, priority }
 */
function messagesForChange(before, after) {
  const out = [];
  const name = after.travelerName || "Mama";
  const a = activity(after.activity);
  const deadline = toDate(after.deadline);
  const prev = before ? before.status : null;
  const now = after.status;

  if (prev !== now) {
    if (now === "active" && prev === null) {
      out.push({
        to: "children", type: "checkin", priority: 4, alarm: false,
        title: `${a.emoji} ${name}: ${a.label}`,
        body: `Zurück bis ca. ${hhmm(deadline)} (${after.durationMin} Min). Bitte mit „Gesehen“ bestätigen.`,
      });
    } else if (now === "active" && (prev === "due" || prev === "escalated" || prev === "sos")) {
      out.push({
        to: "children", type: "extended", priority: prev === "due" ? 2 : 4, alarm: false,
        title: prev === "escalated" ? `✅ Entwarnung: ${name} hat sich gemeldet` : `⏱ ${name} hat verlängert`,
        body: `Neue Rückkehrzeit: ca. ${hhmm(deadline)}.`,
      });
      out.push({ to: "traveler", type: "stop", priority: 1, alarm: false, title: "", body: "" });
    } else if (now === "due") {
      out.push({
        to: "traveler", type: "due", priority: 5, alarm: true,
        title: "⏰ Zeit ist um!",
        body: "Alles in Ordnung? Bitte „Bin zurück“ oder „+15 Min“ drücken.",
      });
    } else if (now === "escalated") {
      out.push({
        to: "children", type: "escalated", priority: 5, alarm: true,
        title: `🚨 ${name} meldet sich nicht!`,
        body: `${a.label}, sollte um ${hhmm(deadline)} zurück sein. ${locationText(after)} Bitte anrufen und „Ich kümmere mich“ drücken.`,
      });
    } else if (now === "sos") {
      out.push({
        to: "children", type: "sos", priority: 5, alarm: true,
        title: `🆘 ${name} braucht Hilfe!`,
        body: `${after.sosReason || "Hilfe-Knopf gedrückt"}. ${locationText(after)}`,
      });
    } else if (now === "done") {
      const wasAlarm = prev === "due" || prev === "escalated" || prev === "sos";
      out.push({
        to: "children", type: "done", priority: wasAlarm ? 4 : 2, alarm: false,
        title: wasAlarm ? `✅ ${name}: alles in Ordnung` : `🏠 ${name} ist zurück`,
        body: after.closedBy ? `Beendet von ${after.closedBy}.` : `${a.label} beendet.`,
      });
      out.push({ to: "traveler", type: "stop", priority: 1, alarm: false, title: "", body: "" });
    }
  } else if (now === "active" && before &&
             toDate(before.deadline)?.getTime() !== deadline?.getTime()) {
    out.push({
      to: "children", type: "extended", priority: 2, alarm: false,
      title: `⏱ ${name} hat verlängert`,
      body: `Neue Rückkehrzeit: ca. ${hhmm(deadline)}.`,
    });
  }

  if (after.handledBy && !(before && before.handledBy)) {
    out.push({
      to: "childrenExcept", except: after.handledBy.uid, type: "handled", priority: 4, alarm: false,
      title: `👉 ${after.handledBy.name} kümmert sich`,
      body: `um ${name}.`,
    });
  }
  return out;
}

module.exports = {
  ESCALATE_AFTER_MIN, REMIND_UNACKED_MIN, REESCALATE_AFTER_MIN,
  activity, hhmm, toDate, mapsUrl, locationText, tickDecision, messagesForChange,
};
