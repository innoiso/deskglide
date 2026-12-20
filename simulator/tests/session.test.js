import test from "node:test";
import assert from "node:assert/strict";

// The session UI only needs this small DOM surface. Keep this test browser-free.
test("disconnect releases drag and cancels both the timer and queued samples", async (t) => {
  const nodes = new Map();
  let fingers = "1";
  const make = (id) => ({
    children: [],
    style: {},
    value: "0",
    listeners: {},
    classList: {
      toggle(key, on) { this[key] = Boolean(on); }
    },
    set checked(value) {
      if (value) fingers = id === "oneFinger" ? "1" : "2";
    },
    append(child) { this.children.push(child); },
    prepend(child) { this.children.unshift(child); },
    addEventListener(name, callback) { this.listeners[name] = callback; },
    click() { this.listeners.click(); }
  });
  function get(id) {
    if (!nodes.has(id)) nodes.set(id, make(id));
    return nodes.get(id);
  }
  const before = globalThis.document;
  globalThis.document = {
    getElementById: get,
    createElement: make,
    querySelector(query) {
      if (query.endsWith(":checked")) return { value: fingers };
      return get(query.includes("'2'") ? "twoFingers" : "oneFinger");
    }
  };
  t.after(() => {
    if (before === undefined) delete globalThis.document;
    else globalThis.document = before;
  });
  let queued;
  const clear = t.mock.method(globalThis, "clearInterval", () => {});
  t.mock.method(globalThis, "setInterval", callback => {
    queued = callback;
    return 1;
  });
  await import("../src/app.js");
  const preset = (label) => get("presetGrid").children.find(b => b.textContent === label);
  assert.ok(get("runButton").disabled);
  get("stepButton").click();
  assert.equal(get("sampleCount").textContent, "0 samples");
  get("connectButton").click();
  assert.equal(get("runButton").disabled, false);
  preset("Two finger scroll").click();
  assert.equal(fingers, "2");
  preset("Camera drift right").click();
  assert.equal(fingers, "1");
  preset("Pinch drag").click();
  assert.ok(get("dragBadge").classList.visible);
  get("runButton").click();
  queued();
  get("connectButton").click();
  assert.equal(clear.mock.callCount(), 1);
  assert.equal(get("runButton").textContent, "Run");
  assert.equal(get("eventMetric").textContent, "Drag end");
  assert.equal(get("dragBadge").classList.visible, false);
  const count = get("sampleCount").textContent;
  queued();
  assert.equal(get("sampleCount").textContent, count);
  assert.equal(JSON.parse(get("exportOutput").value).session.status, "disconnected");
  get("connectButton").click();
  get("stepButton").click();
  assert.equal(get("dragBadge").classList.visible, false);
  assert.equal(Number(get("pinch").value), 0);
});
