# DeskGlide pointer simulator

Try synthetic motion and gestures in a browser. The simulator never opens a camera, pairs with a device or controls the system pointer. See the [native apps](../README.md) to use a real phone.

## Run

From this directory, with Node.js and Python 3 installed, run the following command.

```sh
npm start
```

Open `http://127.0.0.1:4173`.

## Test

```sh
npm test
```

Tests cover calibration, sensor-to-pointer mapping, dead-zone behavior, gesture detection, and profile export.

## Try a session

1. Click `Connect simulator` to start a local simulated session.
2. Adjust camera flow, gyro yaw/pitch, tap strength, pinch, and finger count.
3. Click `Step sample` for one movement frame or `Run` for continuous frames.
4. Use presets for drift, lift, tap, scroll, and drag examples.
5. Click `Calibrate` to average recent samples into the baseline.
6. Tune sensitivity, smoothing, dead zone, and axis inversion.
7. Click `Export JSON` to capture the current profile and session metadata.

## What the simulator models

- The motion sliders model synthetic input. The simulator blends camera and gyroscope values. Native clients use image translation for displacement and motion sensors for lift detection.
- Pinch and tap strength illustrate one early design. Native clients provide dedicated keys for click, drag, scroll and lift.
- A disconnected session stops the timer and releases active gestures. The simulator's exported JSON stays in the page and is separate from native calibration.
