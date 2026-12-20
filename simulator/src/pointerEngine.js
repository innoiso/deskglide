export const DEFAULT_PROFILE = {
  name: "Desk camera hybrid",
  viewport: { width: 960, height: 540 },
  sensitivity: { x: 14, y: 14 },
  weights: { camera: 0.74, gyro: 0.26 },
  smoothing: 0.32,
  deadZone: 0.035,
  invertX: false,
  invertY: false,
  scrollScale: 22,
  clickThreshold: 0.82,
  dragThreshold: 0.72,
  scrollThreshold: 0.48,
  baseline: { cameraFlowX: 0, cameraFlowY: 0, gyroYaw: 0, gyroPitch: 0 }
};

export function cloneProfile(profile = DEFAULT_PROFILE) {
  return JSON.parse(JSON.stringify(profile));
}

export function clamp(value, min, max) {
  return Math.max(min, Math.min(max, value));
}

export function createSession(label = "Local simulator") {
  return {
    id: `sim-${Date.now().toString(36)}`,
    label,
    status: "disconnected",
    createdAt: new Date().toISOString(),
    connectedAt: null,
    sampleCount: 0,
    lastEvent: "Idle"
  };
}

export function setSessionConnected(session, connected) {
  return {
    ...session,
    status: connected ? "connected" : "disconnected",
    connectedAt: connected ? new Date().toISOString() : session.connectedAt
  };
}

export function calibrateBaseline(samples) {
  if (!samples.length) {
    return cloneProfile().baseline;
  }

  const sum = samples.reduce(
    (acc, sample) => ({
      cameraFlowX: acc.cameraFlowX + sample.cameraFlowX,
      cameraFlowY: acc.cameraFlowY + sample.cameraFlowY,
      gyroYaw: acc.gyroYaw + sample.gyroYaw,
      gyroPitch: acc.gyroPitch + sample.gyroPitch
    }),
    { cameraFlowX: 0, cameraFlowY: 0, gyroYaw: 0, gyroPitch: 0 }
  );

  return {
    cameraFlowX: sum.cameraFlowX / samples.length,
    cameraFlowY: sum.cameraFlowY / samples.length,
    gyroYaw: sum.gyroYaw / samples.length,
    gyroPitch: sum.gyroPitch / samples.length
  };
}

export function mapSensorToPointer(sample, previousPointer, profile = DEFAULT_PROFILE) {
  const baseline = profile.baseline ?? DEFAULT_PROFILE.baseline;
  const centeredCameraX = sample.cameraFlowX - baseline.cameraFlowX;
  const centeredCameraY = sample.cameraFlowY - baseline.cameraFlowY;
  const centeredGyroX = sample.gyroYaw - baseline.gyroYaw;
  const centeredGyroY = sample.gyroPitch - baseline.gyroPitch;

  const rawX =
    centeredCameraX * profile.weights.camera +
    centeredGyroX * profile.weights.gyro;
  const rawY =
    centeredCameraY * profile.weights.camera +
    centeredGyroY * profile.weights.gyro;

  const activeX = Math.abs(rawX) < profile.deadZone ? 0 : rawX;
  const activeY = Math.abs(rawY) < profile.deadZone ? 0 : rawY;
  const signX = profile.invertX ? -1 : 1;
  const signY = profile.invertY ? -1 : 1;
  const targetX = previousPointer.x + activeX * profile.sensitivity.x * signX;
  const targetY = previousPointer.y + activeY * profile.sensitivity.y * signY;
  const nextX =
    previousPointer.x + (targetX - previousPointer.x) * (1 - profile.smoothing);
  const nextY =
    previousPointer.y + (targetY - previousPointer.y) * (1 - profile.smoothing);

  return {
    x: clamp(nextX, 0, profile.viewport.width),
    y: clamp(nextY, 0, profile.viewport.height),
    velocity: { x: nextX - previousPointer.x, y: nextY - previousPointer.y },
    raw: { x: rawX, y: rawY }
  };
}

export function updateGestureState(sample, previousState = {}, profile = DEFAULT_PROFILE) {
  const state = {
    dragging: Boolean(previousState.dragging),
    lastTapAt: previousState.lastTapAt ?? 0,
    lastPinch: previousState.lastPinch ?? 0
  };
  const events = [];
  const now = sample.timestamp ?? Date.now();
  const pinch = sample.pinch ?? 0;
  const tapStrength = sample.tapStrength ?? 0;
  const fingers = sample.fingers ?? 1;
  const movement = Math.hypot(sample.cameraFlowX, sample.cameraFlowY);

  if (tapStrength >= profile.clickThreshold && now - state.lastTapAt > 220) {
    events.push({
      type: fingers >= 2 ? "rightClick" : "click",
      label: fingers >= 2 ? "Right click" : "Left click"
    });
    state.lastTapAt = now;
  }

  if (fingers >= 2 && Math.abs(sample.cameraFlowY) >= profile.scrollThreshold) {
    events.push({
      type: "scroll",
      label: sample.cameraFlowY > 0 ? "Scroll down" : "Scroll up",
      deltaY: Math.round(sample.cameraFlowY * profile.scrollScale)
    });
  }

  if (!state.dragging && pinch >= profile.dragThreshold && movement > 0.12) {
    events.push({ type: "dragStart", label: "Drag start" });
    state.dragging = true;
  }

  if (state.dragging && pinch < profile.dragThreshold * 0.55) {
    events.push({ type: "dragEnd", label: "Drag end" });
    state.dragging = false;
  }

  state.lastPinch = pinch;
  return { state, events };
}

export function exportProfile(profile, session) {
  return {
    exportedAt: new Date().toISOString(),
    session: {
      id: session.id,
      label: session.label,
      status: session.status,
      sampleCount: session.sampleCount
    },
    profile: cloneProfile(profile),
    integrationNotes: [
      "Replace simulator samples with DeviceMotionEvent and camera optical-flow samples.",
      "Send normalized movement frames over WebRTC data channel or WebSocket.",
      "Keep calibration on-device and only transmit low-rate movement vectors."
    ]
  };
}

export const SAMPLE_PRESETS = {
  driftRight: {
    label: "Camera drift right",
    sample: { cameraFlowX: 0.66, cameraFlowY: 0.06, gyroYaw: 0.18, gyroPitch: 0.01 }
  },
  liftUp: {
    label: "Lift up",
    sample: { cameraFlowX: -0.04, cameraFlowY: -0.7, gyroYaw: -0.05, gyroPitch: -0.22 }
  },
  tap: {
    label: "One finger tap",
    sample: { cameraFlowX: 0.02, cameraFlowY: 0.01, gyroYaw: 0, gyroPitch: 0, tapStrength: 0.93, fingers: 1 }
  },
  scroll: {
    label: "Two finger scroll",
    sample: { cameraFlowX: 0.01, cameraFlowY: 0.74, gyroYaw: 0, gyroPitch: 0.05, fingers: 2, tapStrength: 0.1 }
  },
  drag: {
    label: "Pinch drag",
    sample: { cameraFlowX: 0.42, cameraFlowY: 0.26, gyroYaw: 0.14, gyroPitch: 0.06, pinch: 0.86, fingers: 1 }
  }
};
