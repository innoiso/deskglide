import {
  DEFAULT_PROFILE,
  SAMPLE_PRESETS,
  calibrateBaseline,
  cloneProfile,
  createSession,
  exportProfile,
  mapSensorToPointer,
  setSessionConnected,
  updateGestureState
} from "./pointerEngine.js";

const profile = cloneProfile(DEFAULT_PROFILE);
let session = createSession();
let pointer = { x: profile.viewport.width / 2, y: profile.viewport.height / 2 };
let gestureState = {};
let running = false;
let timer = null;
let calibrationSamples = [];

const $ = (id) => document.getElementById(id);
const sensorIds = ["cameraFlowX", "cameraFlowY", "gyroYaw", "gyroPitch", "tapStrength", "pinch"];

function numberInput(id) {
  return Number($(id).value);
}

function currentSample() {
  return {
    cameraFlowX: numberInput("cameraFlowX"),
    cameraFlowY: numberInput("cameraFlowY"),
    gyroYaw: numberInput("gyroYaw"),
    gyroPitch: numberInput("gyroPitch"),
    tapStrength: numberInput("tapStrength"),
    pinch: numberInput("pinch"),
    fingers: Number(document.querySelector("input[name='fingers']:checked").value),
    timestamp: Date.now()
  };
}

function syncProfileFromControls() {
  const sensitivity = numberInput("sensitivity");
  profile.sensitivity = { x: sensitivity, y: sensitivity };
  profile.smoothing = numberInput("smoothing");
  profile.deadZone = numberInput("deadZone");
  profile.invertX = $("invertX").checked;
  profile.invertY = $("invertY").checked;
}

function renderValues() {
  [...sensorIds, "sensitivity", "smoothing", "deadZone"].forEach((id) => {
    const output = $(`${id}Value`);
    if (output) output.value = Number($(id).value).toFixed(id === "sensitivity" ? 0 : 2);
  });
}

function renderSession() {
  const disconnected = session.status !== "connected";
  for (const control of [$("runButton"), $("stepButton"), ...$("presetGrid").children]) {
    control.disabled = disconnected;
  }
  $("sessionStatus").textContent = session.status === "connected" ? "Connected" : "Disconnected";
  $("sessionStatus").classList.toggle("connected", session.status === "connected");
  $("sampleCount").textContent = `${session.sampleCount} samples`;
  $("sessionId").textContent = session.id;
  $("connectButton").textContent = session.status === "connected" ? "Disconnect" : "Connect simulator";
}

function renderPointer(mapped) {
  const cursor = $("cursor");
  cursor.style.left = `${(pointer.x / profile.viewport.width) * 100}%`;
  cursor.style.top = `${(pointer.y / profile.viewport.height) * 100}%`;
  $("pointerMetric").textContent = `${Math.round(pointer.x)}, ${Math.round(pointer.y)}`;
  $("velocityMetric").textContent = `${mapped.velocity.x.toFixed(2)}, ${mapped.velocity.y.toFixed(2)}`;
  $("rawMetric").textContent = `${mapped.raw.x.toFixed(2)}, ${mapped.raw.y.toFixed(2)}`;
  $("dragBadge").classList.toggle("visible", gestureState.dragging);
}

function renderBaseline() {
  $("cameraBaseline").textContent = `${profile.baseline.cameraFlowX.toFixed(2)}, ${profile.baseline.cameraFlowY.toFixed(2)}`;
  $("gyroBaseline").textContent = `${profile.baseline.gyroYaw.toFixed(2)}, ${profile.baseline.gyroPitch.toFixed(2)}`;
}

function addEventLog(events) {
  if (!events.length) return;
  const log = $("eventLog");
  events.forEach((event) => {
    const item = document.createElement("li");
    const extra = event.type === "scroll" ? ` delta ${event.deltaY}` : "";
    item.textContent = `${new Date().toLocaleTimeString()} - ${event.label}${extra}`;
    log.prepend(item);
    $("eventMetric").textContent = event.label;
    session.lastEvent = event.label;
  });
  while (log.children.length > 8) log.lastElementChild.remove();
}

function applySample() {
  if (session.status !== "connected") return;
  syncProfileFromControls();
  const sample = currentSample();
  calibrationSamples.push(sample);
  calibrationSamples = calibrationSamples.slice(-12);
  const mapped = mapSensorToPointer(sample, pointer, profile);
  pointer = { x: mapped.x, y: mapped.y };
  const gesture = updateGestureState(sample, gestureState, profile);
  gestureState = gesture.state;
  session = { ...session, sampleCount: session.sampleCount + 1 };
  renderPointer(mapped);
  addEventLog(gesture.events);
  renderSession();

  if (sample.tapStrength > 0) {
    $("tapStrength").value = Math.max(0, sample.tapStrength - 0.18).toFixed(2);
    renderValues();
  }
}

function setPreset(preset) {
  if (session.status !== "connected") return;
  const sample = { tapStrength: 0, pinch: 0, fingers: 1, ...preset.sample };
  Object.entries(sample).forEach(([key, value]) => {
    const input = $(key);
    if (input) input.value = value;
  });
  document.querySelector(`input[name='fingers'][value='${sample.fingers}']`).checked = true;
  renderValues();
  applySample();
}

function setRunning(next) {
  running = next && session.status === "connected";
  $("runButton").textContent = running ? "Pause" : "Run";
  if (timer) clearInterval(timer);
  timer = running ? setInterval(applySample, 180) : null;
}

function renderPresets() {
  Object.values(SAMPLE_PRESETS).forEach((preset) => {
    const button = document.createElement("button");
    button.type = "button";
    button.textContent = preset.label;
    button.addEventListener("click", () => setPreset(preset));
    $("presetGrid").append(button);
  });
}

function exportCurrentProfile() {
  const payload = exportProfile(profile, session);
  $("exportOutput").value = JSON.stringify(payload, null, 2);
}

function init() {
  renderPresets();
  renderValues();
  renderSession();
  renderBaseline();
  exportCurrentProfile();

  sensorIds.concat(["sensitivity", "smoothing", "deadZone"]).forEach((id) => {
    $(id).addEventListener("input", () => {
      renderValues();
      syncProfileFromControls();
    });
  });
  ["invertX", "invertY"].forEach((id) => $(id).addEventListener("change", syncProfileFromControls));

  $("connectButton").addEventListener("click", () => {
    session = setSessionConnected(session, session.status !== "connected");
    if (session.status === "disconnected") {
      setRunning(false);
      if (gestureState.dragging) addEventLog([{ type: "dragEnd", label: "Drag end" }]);
      gestureState = { dragging: false };
      calibrationSamples = [];
      $("tapStrength").value = $("pinch").value = "0";
      $("oneFinger").checked = true;
      renderValues();
      const zero = { x: 0, y: 0 };
      renderPointer({ raw: zero, velocity: zero });
    }
    renderSession();
    exportCurrentProfile();
  });
  $("stepButton").addEventListener("click", applySample);
  $("runButton").addEventListener("click", () => setRunning(!running));
  $("calibrateButton").addEventListener("click", () => {
    profile.baseline = calibrateBaseline(calibrationSamples.length ? calibrationSamples : [currentSample()]);
    renderBaseline();
    exportCurrentProfile();
  });
  $("exportButton").addEventListener("click", exportCurrentProfile);
  $("clearLogButton").addEventListener("click", () => {
    $("eventLog").replaceChildren();
    $("eventMetric").textContent = "Idle";
  });
}

init();
