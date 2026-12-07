const test = require("node:test");
const assert = require("node:assert");
const L = require("../logic");

const t0 = new Date("2026-12-07T10:00:00Z");
const min = (m) => new Date(t0.getTime() + m * 60000);
const base = { travelerName: "Mama", activity: "einkaufen", durationMin: 30,
  travelerUid: "mom", startedAt: t0, deadline: min(30), acks: {} };

test("new check-in notifies children", () => {
  const m = L.messagesForChange(null, { ...base, status: "active" });
  assert.equal(m.length, 1);
  assert.equal(m[0].to, "children");
  assert.match(m[0].title, /Mama: Einkaufen/);
  assert.match(m[0].body, /11:30/); // 10:30Z = 11:30 Wien
});

test("tick: active before deadline does nothing until reminder", () => {
  assert.equal(L.tickDecision({ ...base, status: "active" }, min(2)), null);
  const r = L.tickDecision({ ...base, status: "active" }, min(6));
  assert.deepEqual(r.update, { reminderSent: true });
  assert.equal(r.remind, true);
});

test("tick: deadline passed -> due -> escalated", () => {
  const due = L.tickDecision({ ...base, status: "active", reminderSent: true }, min(31));
  assert.equal(due.update.status, "due");
  const c = { ...base, status: "due", dueAt: min(31) };
  assert.equal(L.tickDecision(c, min(33)), null);
  assert.equal(L.tickDecision(c, min(36)).update.status, "escalated");
});

test("tick: re-escalate once if nobody takes care", () => {
  const c = { ...base, status: "escalated", escalatedAt: min(36) };
  assert.equal(L.tickDecision(c, min(40)), null);
  assert.equal(L.tickDecision(c, min(47)).reescalate, true);
  assert.equal(L.tickDecision({ ...c, reescalated: true }, min(50)), null);
  assert.equal(L.tickDecision({ ...c, handledBy: { uid: "x" } }, min(50)), null);
});

test("due alarms traveler, escalated alarms children with map link", () => {
  const due = L.messagesForChange({ ...base, status: "active" }, { ...base, status: "due" });
  assert.equal(due[0].to, "traveler");
  assert.equal(due[0].alarm, true);
  const esc = L.messagesForChange({ ...base, status: "due" },
    { ...base, status: "escalated", location: { lat: 47.1, lng: 15.4 } });
  assert.equal(esc[0].to, "children");
  assert.equal(esc[0].alarm, true);
  assert.match(esc[0].body, /maps.*47\.1,15\.4/);
});

test("sos created directly alarms children", () => {
  const m = L.messagesForChange(null, { ...base, status: "sos", sosReason: "Ruft Rettung (144)" });
  assert.equal(m[0].type, "sos");
  assert.match(m[0].body, /144/);
});

test("done after alarm gives all-clear and stops traveler alarm", () => {
  const m = L.messagesForChange({ ...base, status: "escalated" }, { ...base, status: "done" });
  assert.ok(m.find((x) => x.to === "children" && /alles in Ordnung/.test(x.title)));
  assert.ok(m.find((x) => x.to === "traveler" && x.type === "stop"));
});

test("extension while active notifies quietly", () => {
  const m = L.messagesForChange({ ...base, status: "active" },
    { ...base, status: "active", deadline: min(45) });
  assert.equal(m.length, 1);
  assert.equal(m[0].priority, 2);
});

test("ack does not notify", () => {
  const m = L.messagesForChange({ ...base, status: "active" },
    { ...base, status: "active", acks: { c1: { name: "Christoph" } } });
  assert.equal(m.length, 0);
});

test("take care notifies the others", () => {
  const m = L.messagesForChange({ ...base, status: "escalated" },
    { ...base, status: "escalated", handledBy: { uid: "c1", name: "Christoph" } });
  assert.equal(m[0].to, "childrenExcept");
  assert.equal(m[0].except, "c1");
});
