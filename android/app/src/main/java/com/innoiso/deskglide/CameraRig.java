package com.innoiso.deskglide;

import android.Manifest;
import android.annotation.SuppressLint;
import android.content.Context;
import android.content.pm.PackageManager;
import android.graphics.ImageFormat;
import android.hardware.Sensor;
import android.hardware.SensorEvent;
import android.hardware.SensorEventListener;
import android.hardware.SensorManager;
import android.hardware.camera2.*;
import android.hardware.camera2.params.OutputConfiguration;
import android.hardware.camera2.params.SessionConfiguration;
import android.hardware.camera2.params.StreamConfigurationMap;
import android.media.Image;
import android.media.ImageReader;
import android.os.Handler;
import android.os.HandlerThread;
import android.os.Looper;
import android.os.SystemClock;
import android.util.Range;
import android.util.Size;

import java.util.Arrays;
import java.util.Comparator;
import java.util.List;
import java.util.Locale;

/** Owns a single Camera2 session and the lifetime of all in-memory camera buffers. */
final class CameraRig implements SensorEventListener {
    enum Lens {
        CLOSE,
        FRONT,
        MAIN
    }

    record Info(
            String name,
            int minimumMM,
            int rotation,
            boolean sensors,
            boolean light,
            String detail) {}

    record Frame(Optics.Reading reading, int count, double seconds, double fps, long capturedMS) {}

    interface Listener {
        void opened(Info info);

        void frame(Frame frame);

        void stopped(Trial report);

        default void light(boolean active, boolean fired) {}

        default void scanned(PairingCode code) {}

        default void view(byte[] data, int degrees) {}
    }

    private final Context app;
    private final CameraManager manager;
    private final SensorManager sensors;
    private final Lens lens;
    private final int displayRotation;
    private final boolean test;
    private boolean recording, showView;
    private TestClip clip;
    private PairScanner scanner;
    private long lastPreview;
    private final Listener listener;
    private final Optics optics = new Optics();
    private final HandlerThread worker = new HandlerThread("DeskGlide capture");
    private final Handler main = new Handler(Looper.getMainLooper());
    private final Handler q;
    private final byte[] pixels = new byte[Optics.SIZE];
    private final Trial report = new Trial();
    private CameraDevice device;
    private CameraCaptureSession session;
    private ImageReader reader;
    private CameraCharacteristics logical;
    private CaptureRequest.Builder request;
    private boolean torch, confirmed, fired;
    private int lightLevel;
    private int generation;
    private boolean closing, finished, opening, paused, calibrated;
    private boolean motionAssist = true;
    private final MotionGate gate = new MotionGate();
    private long startedMS, lastMS, firstNS = -1, lastNS = -1;
    private String physical;
    private Info info;

    CameraRig(Context context, Lens lens, int rotation, boolean test, Listener listener) {
        app = context.getApplicationContext();
        manager = app.getSystemService(CameraManager.class);
        sensors = app.getSystemService(SensorManager.class);
        this.lens = lens;
        displayRotation = rotation;
        this.test = test;
        this.listener = listener;
        worker.start();
        q = new Handler(worker.getLooper());
    }

    void start() {
        start(false);
    }

    void scan() {
        if (test || lens != Lens.MAIN) throw new IllegalStateException("Scan on rear main only");
        scanner = new PairScanner();
        q.post(this::open);
    }

    void start(boolean record) {
        recording = record && test;
        q.post(this::open);
    }

    void view(boolean show) {
        q.post(() -> showView = show);
    }

    void stop() {
        q.post(() -> close(null));
    }

    void flashlight(boolean enabled) {
        q.post(
                () -> {
                    if (closing || session == null || !info.light()) return;
                    try {
                        applyLight(enabled);
                        resetTracking();
                        int pending = generation;
                        q.postDelayed(
                                () -> {
                                    if (!closing && generation == pending && confirmed != torch)
                                        close("Flashlight change unconfirmed.");
                                },
                                1500);
                    } catch (CameraAccessException | RuntimeException e) {
                        close("Flashlight unavailable. Camera stopped.");
                    }
                });
    }

    private void applyLight(boolean enabled) throws CameraAccessException {
        request.set(CaptureRequest.CONTROL_AE_MODE, CameraMetadata.CONTROL_AE_MODE_ON);
        request.set(
                CaptureRequest.FLASH_MODE,
                enabled ? CameraMetadata.FLASH_MODE_TORCH : CameraMetadata.FLASH_MODE_OFF);
        if (enabled && android.os.Build.VERSION.SDK_INT >= 35 && lightLevel > 0) {
            request.set(CaptureRequest.FLASH_STRENGTH_LEVEL, lightLevel);
        }
        request.setTag(++generation);
        torch = enabled;
        session.setRepeatingRequest(request.build(), captureState, q);
    }

    private final CameraCaptureSession.CaptureCallback captureState =
            new CameraCaptureSession.CaptureCallback() {
                @Override
                public void onCaptureCompleted(
                        CameraCaptureSession s, CaptureRequest req, TotalCaptureResult result) {
                    if (closing || !Integer.valueOf(generation).equals(req.getTag())) return;
                    Integer mode = result.get(CaptureResult.FLASH_MODE),
                            state = result.get(CaptureResult.FLASH_STATE);
                    boolean on = mode != null && mode == CameraMetadata.FLASH_MODE_TORCH;
                    boolean lit = state != null && state == CameraMetadata.FLASH_STATE_FIRED;
                    if (confirmed == on && fired == lit) return;
                    confirmed = on;
                    fired = lit;
                    if (on) report.torchApplied = true;
                    if (lit) report.torchFired = true;
                    if (!on && !lit && report.torchApplied) report.torchOffObserved = true;
                    main.post(() -> listener.light(on, lit));
                }
            };

    void calibrate() {
        q.post(this::resetTracking);
    }

    private void resetTracking() {
        optics.reset();
        gate.reset();
        calibrated = false;
    }

    void motionAssist(boolean enabled) {
        q.post(
                () -> {
                    motionAssist = enabled;
                    resetTracking();
                });
    }

    void clutch(boolean active) {
        q.post(
                () -> {
                    paused = active;
                    optics.reposition(lastNS * 1e-9);
                });
    }

    private static float focus(CameraCharacteristics c) {
        Float d = c.get(CameraCharacteristics.LENS_INFO_MINIMUM_FOCUS_DISTANCE);
        Integer calibration = c.get(CameraCharacteristics.LENS_INFO_FOCUS_DISTANCE_CALIBRATION);
        return d != null
                        && calibration != null
                        && calibration
                                != CameraMetadata.LENS_INFO_FOCUS_DISTANCE_CALIBRATION_UNCALIBRATED
                ? d
                : 0;
    }

    private static Size chooseSize(CameraCharacteristics c) {
        StreamConfigurationMap map = c.get(CameraCharacteristics.SCALER_STREAM_CONFIGURATION_MAP);
        Size[] sizes = map == null ? null : map.getOutputSizes(ImageFormat.YUV_420_888);
        if (sizes == null) return null;
        return Arrays.stream(sizes)
                .filter(s -> s.getWidth() >= 160 && s.getHeight() >= 160)
                .min(
                        Comparator.comparingInt(
                                s -> Math.abs(s.getWidth() - 640) + Math.abs(s.getHeight() - 480)))
                .orElse(null);
    }

    @SuppressLint("MissingPermission")
    private void open() {
        if (closing) return;
        if (app.checkSelfPermission(Manifest.permission.CAMERA)
                != PackageManager.PERMISSION_GRANTED) {
            close("Camera permission denied. Allow Camera in app settings.");
            return;
        }
        try {
            String id = null;
            int facing =
                    lens == Lens.FRONT
                            ? CameraMetadata.LENS_FACING_FRONT
                            : CameraMetadata.LENS_FACING_BACK;
            for (String candidate : manager.getCameraIdList()) {
                CameraCharacteristics c = manager.getCameraCharacteristics(candidate);
                if (Integer.valueOf(facing).equals(c.get(CameraCharacteristics.LENS_FACING))
                        && chooseSize(c) != null) {
                    id = candidate;
                    logical = c;
                    break;
                }
            }
            if (id == null) {
                close("This camera is unavailable.");
                return;
            }
            CameraCharacteristics selected = logical;
            if (lens == Lens.CLOSE) {
                for (String sub : logical.getPhysicalCameraIds()) {
                    CameraCharacteristics p = manager.getCameraCharacteristics(sub);
                    if (focus(p) > focus(selected) && chooseSize(p) != null) {
                        selected = p;
                        physical = sub;
                    }
                }
            }
            float diopters = focus(selected);
            int mm = diopters > 0 ? Math.round(1000 / diopters) : 0;
            Size size = chooseSize(selected);
            if (size == null) {
                close("No compatible camera resolution.");
                return;
            }
            Integer degrees = selected.get(CameraCharacteristics.SENSOR_ORIENTATION);
            int rotation =
                    ((degrees == null ? 0 : degrees)
                                    + (lens == Lens.FRONT ? 1 : -1) * displayRotation
                                    + 360)
                            % 360;
            boolean hasMotion =
                    scanner == null
                            && (listen(Sensor.TYPE_GRAVITY)
                                    | listen(Sensor.TYPE_LINEAR_ACCELERATION)
                                    | listen(Sensor.TYPE_GYROSCOPE));
            String name =
                    lens == Lens.FRONT ? "Front" : physical != null ? "Close focus" : "Rear main";
            String details =
                    String.format(
                            Locale.US,
                            "%s · %s · %d×%d · %s",
                            name,
                            mm == 0 ? "fixed / unknown" : "~" + mm + " mm min",
                            size.getWidth(),
                            size.getHeight(),
                            hasMotion ? "IMU" : "optical");
            boolean light =
                    lens != Lens.FRONT
                            && Boolean.TRUE.equals(
                                    logical.get(CameraCharacteristics.FLASH_INFO_AVAILABLE));
            if (light && android.os.Build.VERSION.SDK_INT >= 35) {
                Integer normal =
                        logical.get(CameraCharacteristics.FLASH_TORCH_STRENGTH_DEFAULT_LEVEL);
                Integer max = logical.get(CameraCharacteristics.FLASH_TORCH_STRENGTH_MAX_LEVEL);
                if (normal != null && max != null && max > 1)
                    lightLevel = Math.max(1, Math.min(8, normal));
            }
            info = new Info(name, mm, rotation, hasMotion, light, details);
            report.camera =
                    details + " · camera " + id + (physical == null ? "" : " / " + physical);
            if (recording) {
                try {
                    clip = new TestClip(app, rotation, report.id);
                } catch (java.io.IOException e) {
                    close("Recording unavailable. Try the standard test.");
                    return;
                }
            }
            reader =
                    ImageReader.newInstance(
                            size.getWidth(), size.getHeight(), ImageFormat.YUV_420_888, 3);
            reader.setOnImageAvailableListener(this::onImage, q);
            startedMS = SystemClock.elapsedRealtime();
            q.postDelayed(watchdog, 300);
            manager.openCamera(id, callbacks, q);
            opening = true;
        } catch (CameraAccessException | RuntimeException e) {
            close("Cannot open this lens. Try Main. " + e.getClass().getSimpleName());
        }
    }

    private boolean listen(int type) {
        Sensor s = sensors.getDefaultSensor(type);
        return s != null && sensors.registerListener(this, s, SensorManager.SENSOR_DELAY_GAME, q);
    }

    @Override
    public void onSensorChanged(SensorEvent event) {
        float[] v = event.values;
        long ms = SystemClock.elapsedRealtime();
        switch (event.sensor.getType()) {
            case Sensor.TYPE_GRAVITY -> gate.gravity(v[0], v[1], v[2], ms, calibrated);
            case Sensor.TYPE_LINEAR_ACCELERATION -> gate.acceleration(v[2], ms);
            case Sensor.TYPE_GYROSCOPE -> gate.rotation(v[0], v[1], v[2], ms);
        }
    }

    @Override
    public void onAccuracyChanged(Sensor s, int accuracy) {}

    private final CameraDevice.StateCallback callbacks =
            new CameraDevice.StateCallback() {
                @Override
                public void onOpened(CameraDevice d) {
                    opening = false;
                    device = d;
                    if (closing) {
                        d.close();
                        return;
                    }
                    try {
                        OutputConfiguration output = new OutputConfiguration(reader.getSurface());
                        if (physical != null) output.setPhysicalCameraId(physical);
                        SessionConfiguration config =
                                new SessionConfiguration(
                                        SessionConfiguration.SESSION_REGULAR,
                                        List.of(output),
                                        q::post,
                                        configuration);
                        d.createCaptureSession(config);
                    } catch (CameraAccessException | RuntimeException e) {
                        close("Could not start this camera. Try Main.");
                    }
                }

                @Override
                public void onDisconnected(CameraDevice d) {
                    lost(d, "Camera disconnected.");
                }

                @Override
                public void onError(CameraDevice d, int code) {
                    lost(d, "Camera unavailable (" + code + "). Close other camera apps.");
                }

                private void lost(CameraDevice d, String error) {
                    opening = false;
                    device = d;
                    if (closing) d.close();
                    else close(error);
                }

                @Override
                public void onClosed(CameraDevice d) {
                    device = null;
                    opening = false;
                    if (!closing) close("Camera closed unexpectedly.");
                    complete(true);
                }
            };

    private final CameraCaptureSession.StateCallback configuration =
            new CameraCaptureSession.StateCallback() {
                @Override
                public void onConfigured(CameraCaptureSession s) {
                    if (closing) {
                        s.close();
                        return;
                    }
                    session = s;
                    try {
                        CaptureRequest.Builder b =
                                device.createCaptureRequest(CameraDevice.TEMPLATE_PREVIEW);
                        b.addTarget(reader.getSurface());
                        b.set(
                                CaptureRequest.CONTROL_VIDEO_STABILIZATION_MODE,
                                CameraMetadata.CONTROL_VIDEO_STABILIZATION_MODE_OFF);
                        b.set(
                                CaptureRequest.LENS_OPTICAL_STABILIZATION_MODE,
                                CameraMetadata.LENS_OPTICAL_STABILIZATION_MODE_OFF);
                        int[] modes = logical.get(CameraCharacteristics.CONTROL_AF_AVAILABLE_MODES);
                        int af = CameraMetadata.CONTROL_AF_MODE_CONTINUOUS_PICTURE;
                        if (modes != null && Arrays.stream(modes).anyMatch(x -> x == af))
                            b.set(CaptureRequest.CONTROL_AF_MODE, af);
                        Range<Integer>[] rates =
                                logical.get(
                                        CameraCharacteristics
                                                .CONTROL_AE_AVAILABLE_TARGET_FPS_RANGES);
                        if (rates != null) {
                            Arrays.stream(rates)
                                    .filter(r -> r.getUpper() == 30)
                                    .max(Comparator.comparingInt(r -> r.getLower()))
                                    .ifPresent(
                                            r ->
                                                    b.set(
                                                            CaptureRequest
                                                                    .CONTROL_AE_TARGET_FPS_RANGE,
                                                            r));
                        }
                        request = b;
                        applyLight(false);
                        main.post(() -> listener.opened(info));
                    } catch (CameraAccessException | RuntimeException e) {
                        close("Camera stream rejected. Try Main.");
                    }
                }

                @Override
                public void onConfigureFailed(CameraCaptureSession s) {
                    s.close();
                    close("This lens cannot stream directly. Try Main.");
                }
            };

    private void onImage(ImageReader source) {
        if (closing) return;
        long now = SystemClock.elapsedRealtime(), begin = System.nanoTime();
        try (Image image = source.acquireLatestImage()) {
            if (image == null || image.getTimestamp() <= lastNS) return;
            Image.Plane plane = image.getPlanes()[0];
            if (scanner != null) {
                lastNS = image.getTimestamp();
                lastMS = now;
                if (now - lastPreview < 85) return;
                lastPreview = now;
                int side = Math.min(image.getWidth(), image.getHeight());
                byte[] square =
                        PairScanner.center(
                                plane.getBuffer().slice(),
                                image.getWidth(),
                                image.getHeight(),
                                plane.getRowStride());
                try {
                    PairingCode code = scanner.decode(square, side);
                    if (code != null) {
                        main.post(() -> listener.scanned(code));
                        q.post(() -> close(null));
                    } else {
                        byte[] snapshot = PairScanner.thumbnail(square, side);
                        main.post(
                                () -> {
                                    listener.view(snapshot, info.rotation());
                                    Arrays.fill(snapshot, (byte) 0);
                                });
                    }
                } finally {
                    Arrays.fill(square, (byte) 0);
                }
                return;
            }
            if (plane.getPixelStride() != 1
                    || !Optics.sample(
                            plane.getBuffer().slice(),
                            image.getWidth(),
                            image.getHeight(),
                            plane.getRowStride(),
                            pixels)) {
                close("Unsupported luma format.");
                return;
            }
            lastNS = image.getTimestamp();
        } catch (RuntimeException e) {
            close("Lost camera frame.");
            return;
        }
        lastMS = now;
        if (firstNS < 0) firstNS = lastNS;
        double seconds = (lastNS - firstNS) * 1e-9;
        int reason = motionAssist ? gate.reason(now) : 0;
        report.motionReasons[reason]++;
        Optics.Reading reading =
                optics.process(pixels, lastNS * 1e-9, reason != 0, paused, info.rotation());
        calibrated = reading.calibration() == 100;
        report.add(reading, seconds, (System.nanoTime() - begin) * 1e-6, pixels, test);
        if (clip != null) {
            try {
                clip.add(pixels, seconds);
            } catch (Exception e) {
                close("Video encoding failed. The previous clip is unchanged.");
                return;
            }
        }
        if (showView && now - lastPreview >= 90) {
            lastPreview = now;
            byte[] snapshot = pixels.clone();
            main.post(
                    () -> {
                        listener.view(snapshot, info.rotation());
                        Arrays.fill(snapshot, (byte) 0);
                    });
        }
        Frame frame = new Frame(reading, report.frames, seconds, report.fps(), now);
        main.post(() -> listener.frame(frame));
        if (test && seconds >= 10) close(null);
    }

    private final Runnable watchdog =
            new Runnable() {
                @Override
                public void run() {
                    if (closing) return;
                    long now = SystemClock.elapsedRealtime();
                    if (scanner != null && now - startedMS > 60000) {
                        close("Scan timed out. Tap Pair with Mac to retry.");
                        return;
                    }
                    if ((lastMS == 0 ? now - startedMS > 6000 : now - lastMS > 1250)
                            || (test && now - startedMS > 18000)) {
                        close("No fresh frames. Check camera access.");
                        return;
                    }
                    q.postDelayed(this, 250);
                }
            };

    private void close(String error) {
        if (closing) return;
        closing = true;
        report.error = error;
        q.removeCallbacks(watchdog);
        sensors.unregisterListener(this);
        if (session != null) {
            if (torch) {
                try {
                    applyLight(false);
                } catch (CameraAccessException | RuntimeException ignored) {
                    /* close also extinguishes the torch */
                }
            }
            session.close();
            session = null;
        }
        request = null;
        if (reader != null) {
            reader.setOnImageAvailableListener(null, null);
            reader.close();
            reader = null;
        }
        Arrays.fill(pixels, (byte) 0);
        optics.release();
        if (device != null) device.close();
        if (!opening && device == null) complete(true);
        else q.postDelayed(() -> complete(false), 2500);
    }

    private void complete(boolean confirmed) {
        if (finished) {
            if (!opening) worker.quitSafely();
            return;
        }
        finished = true;
        report.closed = confirmed && reader == null && session == null;
        if (clip != null) {
            if (report.closed && report.error == null && report.seconds >= 10) {
                try {
                    report.encoded = clip.finish();
                } catch (Exception e) {
                    report.error = "Could not finalize clip. The previous clip is unchanged.";
                }
            } else clip.abort();
            clip = null;
        }
        main.post(() -> listener.stopped(report));
        // An outstanding open still needs to receive onOpened so it can close.
        if (!opening) worker.quitSafely();
    }
}
