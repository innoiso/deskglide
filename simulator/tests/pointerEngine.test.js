import test from "node:test";
import assert from "node:assert/strict";
import {
  DEFAULT_PROFILE,
  calibrateBaseline,
  cloneProfile,
  createSession,
  exportProfile,
  mapSensorToPointer,
  updateGestureState
} from "../src/pointerEngine.js";

test("calibrateBaseline averages sensor offsets", () => {
  const baseline = calibrateBaseline([
    { cameraFlowX: 0.2, cameraFlowY: -0.2, gyroYaw: 0.1, gyroPitch: -0.1 },
    { cameraFlowX: 0.4, cameraFlowY: -0.4, gyroYaw: 0.3, gyroPitch: -0.3 }
  ]);

  assert.deepEqual(baseline, {
    cameraFlowX: 0.30000000000000004,
    cameraFlowY: -0.30000000000000004,
    gyroYaw: 0.2,
    gyroPitch: -0.2
  });
});

test("mapSensorToPointer applies baseline, smoothing, sensitivity, and bounds", () => {
  const profile = cloneProfile(DEFAULT_PROFILE);
  profile.smoothing = 0;
  profile.sensitivity = { x: 10, y: 10 };
  profile.viewport = { width: 100, height: 80 };
  profile.baseline = { cameraFlowX: 0.1, cameraFlowY: 0, gyroYaw: 0, gyroPitch: 0 };

  const pointer = mapSensorToPointer(
    { cameraFlowX: 1.1, cameraFlowY: -1, gyroYaw: 0, gyroPitch: 0 },
    { x: 95, y: 4 },
    profile
  );

  assert.equal(pointer.x, 100);
  assert.equal(pointer.y, 0);
  assert.ok(pointer.velocity.x > 0);
  assert.ok(pointer.velocity.y < 0);
});

test("mapSensorToPointer ignores dead-zone motion", () => {
  const profile = cloneProfile(DEFAULT_PROFILE);
  profile.deadZone = 0.5;
  profile.smoothing = 0;
  const pointer = mapSensorToPointer(
    { cameraFlowX: 0.1, cameraFlowY: 0.1, gyroYaw: 0.1, gyroPitch: 0.1 },
    { x: 20, y: 30 },
    profile
  );

  assert.equal(pointer.x, 20);
  assert.equal(pointer.y, 30);
});

test("updateGestureState detects clicks, right clicks, scroll, and drag lifecycle", () => {
  const profile = cloneProfile(DEFAULT_PROFILE);
  let gestureState = {};

  let result = updateGestureState(
    { cameraFlowX: 0, cameraFlowY: 0, tapStrength: 0.9, fingers: 1, timestamp: 1000 },
    gestureState,
    profile
  );
  assert.equal(result.events[0].type, "click");
  gestureState = result.state;

  result = updateGestureState(
    { cameraFlowX: 0, cameraFlowY: 0, tapStrength: 0.9, fingers: 2, timestamp: 1300 },
    gestureState,
    profile
  );
  assert.equal(result.events[0].type, "rightClick");
  gestureState = result.state;

  result = updateGestureState(
    { cameraFlowX: 0, cameraFlowY: 0.8, tapStrength: 0.1, fingers: 2, timestamp: 1600 },
    gestureState,
    profile
  );
  assert.equal(result.events[0].type, "scroll");
  assert.equal(result.events[0].deltaY, 18);
  gestureState = result.state;

  result = updateGestureState(
    { cameraFlowX: 0.4, cameraFlowY: 0.2, pinch: 0.9, fingers: 1, timestamp: 1700 },
    gestureState,
    profile
  );
  assert.equal(result.events[0].type, "dragStart");
  assert.equal(result.state.dragging, true);

  result = updateGestureState(
    { cameraFlowX: 0.1, cameraFlowY: 0.1, pinch: 0.1, fingers: 1, timestamp: 1800 },
    result.state,
    profile
  );
  assert.equal(result.events[0].type, "dragEnd");
  assert.equal(result.state.dragging, false);
});

test("exportProfile includes session metadata and future integration notes", () => {
  const session = createSession("Test session");
  const exported = exportProfile(DEFAULT_PROFILE, { ...session, sampleCount: 12 });

  assert.equal(exported.session.sampleCount, 12);
  assert.equal(exported.profile.name, DEFAULT_PROFILE.name);
  assert.ok(exported.integrationNotes.some((note) => note.includes("DeviceMotionEvent")));
});
