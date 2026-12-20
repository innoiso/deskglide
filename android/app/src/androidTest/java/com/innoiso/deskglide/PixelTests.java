package com.innoiso.deskglide;

import static org.junit.Assert.*;

import android.Manifest;
import android.app.Instrumentation;
import android.content.Context;
import android.content.ContextWrapper;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.os.Bundle;
import android.os.SystemClock;
import android.view.MotionEvent;
import android.view.View;
import android.view.ViewGroup;

import androidx.test.ext.junit.runners.AndroidJUnit4;
import androidx.test.platform.app.InstrumentationRegistry;

import org.junit.*;
import org.junit.runner.RunWith;

import java.nio.ByteBuffer;
import java.util.Arrays;
import java.util.Random;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicReference;
import java.util.function.BooleanSupplier;

@RunWith(AndroidJUnit4.class)
public class PixelTests {
    private final Instrumentation runner = InstrumentationRegistry.getInstrumentation();
    private final Context context = runner.getTargetContext();
    private final Bundle args = InstrumentationRegistry.getArguments();
    private MainActivity activity;

    private void launch() {
        Intent intent =
                new Intent(context, MainActivity.class)
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_CLEAR_TASK);
        activity = (MainActivity) runner.startActivitySync(intent);
        runner.waitForIdleSync();
        assertNotNull(activity);
    }

    private void main(Runnable r) {
        runner.runOnMainSync(r);
    }

    private void until(String message, long ms, BooleanSupplier condition) {
        long until = SystemClock.elapsedRealtime() + ms;
        boolean[] ok = {false};
        do {
            main(() -> ok[0] = condition.getAsBoolean());
            if (ok[0]) return;
            SystemClock.sleep(45);
        } while (SystemClock.elapsedRealtime() < until);
        fail(message);
    }

    private static View button(View v, String title) {
        if (v.getVisibility() != View.VISIBLE) return null;
        if (title.contentEquals(v.getContentDescription() == null ? "" : v.getContentDescription()))
            return v;
        if (v instanceof ViewGroup group) {
            for (int i = 0; i < group.getChildCount(); i++) {
                View found = button(group.getChildAt(i), title);
                if (found != null) return found;
            }
        }
        return null;
    }

    private View control(String title) {
        return button(activity.getWindow().getDecorView(), title);
    }

    private void tap(String title) {
        main(
                () -> {
                    View v = control(title);
                    assertNotNull(title, v);
                    assertTrue("Hidden: " + title, v.isShown());
                    assertTrue("Disabled: " + title, v.isEnabled());
                    assertTrue("No action: " + title, v.performClick());
                });
    }

    private void touch(String name, int action, float y) {
        main(
                () -> {
                    View view = control(name);
                    assertNotNull(view);
                    long t = SystemClock.uptimeMillis();
                    MotionEvent event = MotionEvent.obtain(t, t, action, 12, y, 0);
                    view.dispatchTouchEvent(event);
                    event.recycle();
                });
    }

    private void status(String text) {
        Bundle b = new Bundle();
        b.putString(Instrumentation.REPORT_KEY_STREAMRESULT, "\n" + text + "\n");
        runner.sendStatus(2, b);
    }

    @After
    public void quit() {
        if (activity != null) {
            main(activity::stop);
            until("Camera cleanup incomplete", 5500, () -> !activity.cameraInUse());
            main(activity::finish);
            runner.waitForIdleSync();
        }
    }

    @Test
    public void canceledReportDoesNotReplaceEarlierResult() throws Exception {
        Trial a = new Trial(), b = new Trial();
        a.camera = "Synthetic completed trial";
        b.error = "Synthetic canceled trial";
        TestArchive.Entry first = TestArchive.entry(context, a.id),
                second = TestArchive.entry(context, b.id);
        try {
            TestArchive.save(context, a);
            TestArchive.save(context, b);
            assertTrue(TestArchive.list(context).containsAll(java.util.List.of(first, second)));
            assertTrue(first.read().contains(a.camera));
            assertTrue(second.read().contains(b.error));
            assertFalse(first.clip().isFile());
            assertTrue(second.delete());
            assertTrue(first.report().isFile());
        } finally {
            first.delete();
            second.delete();
        }
    }

    private static byte[] readEntry(java.io.InputStream input) throws java.io.IOException {
        java.io.ByteArrayOutputStream data = new java.io.ByteArrayOutputStream();
        byte[] buffer = new byte[1024];
        int n;
        while ((n = input.read(buffer)) != -1) data.write(buffer, 0, n);
        return data.toByteArray();
    }

    @Test
    public void exportRequiresExplicitVideoSelection() throws Exception {
        Trial trial = new Trial();
        trial.camera = "Synthetic test";
        TestArchive.Entry item = TestArchive.entry(context, trial.id);
        byte[] example = {1, 2, 3, 4};
        try {
            TestArchive.save(context, trial);
            java.nio.file.Files.write(item.clip().toPath(), example);
            for (boolean include : new boolean[] {false, true}) {
                java.io.ByteArrayOutputStream stream = new java.io.ByteArrayOutputStream();
                TestExport.write(java.util.List.of(item), include, stream);
                try (java.util.zip.ZipInputStream input =
                        new java.util.zip.ZipInputStream(
                                new java.io.ByteArrayInputStream(stream.toByteArray()))) {
                    assertEquals(item.report().getName(), input.getNextEntry().getName());
                    assertArrayEquals(
                            item.read().getBytes(java.nio.charset.StandardCharsets.UTF_8),
                            readEntry(input));
                    if (include) {
                        assertEquals(item.clip().getName(), input.getNextEntry().getName());
                        assertArrayEquals(example, readEntry(input));
                    }
                    assertNull(input.getNextEntry());
                }
            }
            assertTrue(item.report().isFile() && item.clip().isFile());
        } finally {
            item.delete();
        }
    }

    @Test
    public void emulatorDownloadsContainsOnlySelectedReport() throws Exception {
        Assume.assumeTrue(
                "Emulator storage test only",
                "yes".equals(args.getString("export"))
                        && android.os.Build.FINGERPRINT.contains("sdk_gphone"));
        Trial synthetic = new Trial();
        TestArchive.Entry item = TestArchive.entry(context, synthetic.id);
        android.net.Uri uri = null;
        try {
            TestArchive.save(context, synthetic);
            java.nio.file.Files.write(item.clip().toPath(), new byte[] {1, 2});
            uri = TestExport.save(context, java.util.List.of(item), false);
            try (java.util.zip.ZipInputStream input =
                    new java.util.zip.ZipInputStream(
                            context.getContentResolver().openInputStream(uri))) {
                assertEquals(item.report().getName(), input.getNextEntry().getName());
                assertNull(input.getNextEntry());
            }
            status("Local Downloads export verified with a synthetic report. No video.");
        } finally {
            item.delete();
            if (uri != null) context.getContentResolver().delete(uri, null, null);
        }
    }

    @Test
    public void nativeKnownTranslationsAndLowTexture() {
        byte[] a = new byte[Optics.SIZE], b = new byte[Optics.SIZE];
        new Random(143).nextBytes(a);
        double[] result = new double[8];
        for (int[] d : new int[][] {{0, 0}, {-8, 5}, {15, -20}, {-25, -27}}) {
            for (int y = 0; y < 160; ++y)
                for (int x = 0; x < 160; ++x)
                    b[y * 160 + x] =
                            a[
                                    Math.max(0, Math.min(159, y - d[1])) * 160
                                            + Math.max(0, Math.min(159, x - d[0]))];
            Optics.match(a, b, result);
            assertEquals(0, result[0], 0);
            assertEquals(d[0], result[1], .15);
            assertEquals(d[1], result[2], .15);
        }
        Arrays.fill(b, (byte) 110);
        Optics.match(a, b, result);
        assertEquals(Optics.FLAT, result[0], 0);
        Arrays.fill(b, (byte) 0);
        Optics.match(a, b, result);
        assertEquals(Optics.DARK, result[0], 0);
        assertFalse(Optics.sample(ByteBuffer.allocateDirect(16), 640, 480, 640, b));
        Optics engine = new Optics();
        for (int i = 0; i < 80; i++) {
            Optics.Reading r = engine.process(a, i / 30.0, false, false, 90);
            if (i > 25) assertTrue(r.valid());
            assertEquals(0, r.length(), 0);
        }
        assertEquals(Optics.LIFT, engine.process(a, 2.7, true, false, 90).issue());
        assertEquals(Optics.PAUSED, engine.process(a, 2.8, false, true, 90).issue());
    }

    @Test
    public void simulatedDenialDoesNotOpenCamera() throws Exception {
        Context denied =
                new ContextWrapper(context) {
                    @Override
                    public Context getApplicationContext() {
                        return this;
                    }

                    @Override
                    public int checkSelfPermission(String permission) {
                        return PackageManager.PERMISSION_DENIED;
                    }
                };
        CountDownLatch stopped = new CountDownLatch(1);
        AtomicReference<Trial> outcome = new AtomicReference<>();
        CameraRig rig =
                new CameraRig(
                        denied,
                        CameraRig.Lens.CLOSE,
                        0,
                        true,
                        new CameraRig.Listener() {
                            public void opened(CameraRig.Info i) {
                                fail("Opened without permission");
                            }

                            public void frame(CameraRig.Frame f) {
                                fail("Frame without permission");
                            }

                            public void stopped(Trial r) {
                                outcome.set(r);
                                stopped.countDown();
                            }
                        });
        rig.start();
        assertTrue(stopped.await(5, TimeUnit.SECONDS));
        Trial report = outcome.get();
        assertTrue(report.closed);
        assertEquals(0, report.frames);
        assertTrue(report.error.contains("denied"));
    }

    @Test
    public void previewClickDragCancelAndScroll() {
        launch();
        tap("Setup & tests");
        tap("Try buttons");
        tap("Left click");
        assertEquals("Left click", activity.pad.event());
        tap("Right click");
        assertEquals("Right click", activity.pad.event());
        touch("Hold drag", MotionEvent.ACTION_DOWN, 35);
        assertTrue(activity.pad.dragging());
        main(() -> activity.pad.move(40, -15));
        assertTrue(activity.pad.cursorX() > .5f);
        assertTrue(activity.pad.cursorY() < .5f);
        touch("Hold drag", MotionEvent.ACTION_CANCEL, 35);
        assertFalse(activity.pad.dragging());
        touch("↕  Scroll", MotionEvent.ACTION_DOWN, 90);
        touch("↕  Scroll", MotionEvent.ACTION_MOVE, 10);
        touch("↕  Scroll", MotionEvent.ACTION_UP, 10);
        assertTrue(activity.pad.event().contains("Scroll"));
        touch("Hold drag", MotionEvent.ACTION_DOWN, 30);
        touch("Hold lift", MotionEvent.ACTION_DOWN, 30);
        assertFalse(activity.pad.dragging());
        touch("Hold lift", MotionEvent.ACTION_UP, 30);
        main(() -> assertNull(control("Turn flashlight on")));
    }

    @Test
    public void mouseKeysAndPalmRejection() {
        launch();
        main(
                () -> {
                    java.util.List<String> events = new java.util.ArrayList<>();
                    boolean[] ready = {true};
                    MouseMode view =
                            new MouseMode(
                                    activity,
                                    new Controls(activity),
                                    new MouseMode.Delegate() {
                                        public boolean canPress() {
                                            return ready[0];
                                        }

                                        public void action(String kind, int delta) {
                                            events.add(kind);
                                        }

                                        public void lift(boolean held) {
                                            events.add(held ? "lift" : "lower");
                                        }

                                        public void trackpad() {
                                            events.add("trackpad");
                                        }

                                        public void exit() {
                                            events.add("exit");
                                        }

                                        public void stop() {
                                            events.add("stop");
                                        }

                                        public void light() {
                                            events.add("light");
                                        }
                                    });
                    view.measure(
                            View.MeasureSpec.makeMeasureSpec(1080, View.MeasureSpec.EXACTLY),
                            View.MeasureSpec.makeMeasureSpec(2150, View.MeasureSpec.EXACTLY));
                    view.layout(0, 0, 1080, 2150);
                    assertNull(button(view, "On-screen cursor preview"));
                    int inertTop = Math.max(1000, new Controls(activity).dp(325));
                    for (int y = inertTop; y < 2140; y += 100) {
                        for (int x = 25; x < 1050; x += 100) {
                            dispatch(view, MotionEvent.ACTION_DOWN, x, y);
                            dispatch(view, MotionEvent.ACTION_MOVE, x, y - 400);
                            dispatch(view, MotionEvent.ACTION_UP, x, y - 400);
                        }
                    }
                    assertTrue(events.toString(), events.isEmpty());
                    View left = button(view, "Left button"), right = button(view, "Right button");
                    assertNotNull(left);
                    assertNotNull(right);
                    ready[0] = false;
                    dispatch(left, MotionEvent.ACTION_DOWN, 12, 40);
                    ready[0] = true;
                    dispatch(left, MotionEvent.ACTION_UP, 12, 40);
                    dispatch(right, MotionEvent.ACTION_DOWN, 12, 80);
                    view.trackingLost();
                    dispatch(right, MotionEvent.ACTION_MOVE, 12, 10);
                    dispatch(right, MotionEvent.ACTION_UP, 12, 10);
                    assertTrue("Stale presses must not resume", events.isEmpty());
                    dispatch(left, MotionEvent.ACTION_DOWN, 12, 40);
                    dispatch(left, MotionEvent.ACTION_UP, 12, 40);
                    dispatch(right, MotionEvent.ACTION_DOWN, 12, 40);
                    dispatch(right, MotionEvent.ACTION_UP, 12, 40);
                    dispatch(left, MotionEvent.ACTION_DOWN, 12, 40);
                    dispatch(left, MotionEvent.ACTION_CANCEL, 12, 40);
                    dispatch(right, MotionEvent.ACTION_DOWN, 12, 80);
                    dispatch(right, MotionEvent.ACTION_MOVE, 12, 10);
                    dispatch(right, MotionEvent.ACTION_UP, 12, 10);
                    dispatch(left, MotionEvent.ACTION_DOWN, 12, 40);
                    dispatch(right, MotionEvent.ACTION_DOWN, 12, 40);
                    dispatch(right, MotionEvent.ACTION_UP, 12, 40);
                    dispatch(left, MotionEvent.ACTION_UP, 12, 40);
                    assertEquals(
                            java.util.List.of("left", "right", "scroll", "lift", "lower"), events);
                });
    }

    private void dispatch(View v, int action, float x, float y) {
        long t = SystemClock.uptimeMillis();
        MotionEvent event = MotionEvent.obtain(t, t, action, x, y, 0);
        v.dispatchTouchEvent(event);
        event.recycle();
    }

    private void assertReachable(String title) {
        View v = control(title);
        assertNotNull(title, v);
        android.graphics.Rect shown = new android.graphics.Rect();
        assertTrue(title + " is off screen", v.getGlobalVisibleRect(shown));
        assertTrue(
                title + " is clipped",
                shown.height() >= v.getHeight() - 1 && shown.width() >= v.getWidth() - 1);
    }

    @Test
    public void primaryActionsStayVisible() {
        launch();
        main(
                () -> {
                    assertReachable("Pair with Mac");
                    assertReachable("Mouse mode");
                    assertReachable("Trackpad");
                    assertReachable("Setup guide");
                    assertReachable("Setup & tests");
                });
        tap("Setup & tests");
        runner.waitForIdleSync();
        main(
                () -> {
                    assertReachable("Start camera");
                    assertReachable("Done");
                });
    }

    @Test
    public void mouseLiveLayout() {
        Assume.assumeTrue("Opt-in only", "yes".equals(args.getString("live")));
        launch();
        chooseMouse("Mouse mode");
        until(
                "Could not enter mouse mode",
                6000,
                () -> activity.inMouse() && activity.mouse.getHeight() > 0);
        main(
                () -> {
                    View root = activity.getWindow().getDecorView();
                    assertFalse(activity.pad.isShown());
                    assertNull(control("On-screen cursor preview"));
                    assertNotNull(control("Left button"));
                    assertNotNull(control("Right button"));
                    String old = activity.pad.event();
                    float x = root.getWidth() * .6f, y = root.getHeight() * .7f;
                    dispatch(root, MotionEvent.ACTION_DOWN, x, y);
                    dispatch(root, MotionEvent.ACTION_MOVE, x, 100);
                    dispatch(root, MotionEvent.ACTION_UP, x, 100);
                    assertEquals(old, activity.pad.event());
                    status("Mouse mode · preview hidden · inert palm swipe");
                });
        int[] original = new int[2], adjusted = new int[2];
        int[] heights = new int[2];
        main(
                () -> {
                    control("Left button").getLocationOnScreen(original);
                    heights[0] = control("Left button").getHeight();
                });
        tap("Adjust");
        main(
                () -> {
                    assertTrue(activity.mouse.editing());
                    String last = activity.pad.event();
                    dispatch(control("Left button"), MotionEvent.ACTION_DOWN, 35, 45);
                    dispatch(control("Left button"), MotionEvent.ACTION_UP, 35, 45);
                    assertEquals(last, activity.pad.event());
                    ((android.widget.SeekBar) control("Button height")).setProgress(167);
                    ((android.widget.SeekBar) control("Button position")).setProgress(56);
                });
        runner.waitForIdleSync();
        main(
                () -> {
                    assertReachable("Done");
                    assertReachable("Stop");
                    control("Left button").getLocationOnScreen(adjusted);
                    heights[1] = control("Left button").getHeight();
                    assertTrue(adjusted[1] > original[1]);
                    assertTrue(heights[1] > heights[0]);
                });
        tap("Done");
        assertFalse(activity.mouse.editing());
        tap("Exit mode");
        chooseMouse("Mouse mode");
        runner.waitForIdleSync();
        main(
                () -> {
                    assertEquals(heights[1], control("Left button").getHeight());
                    assertFalse(activity.pad.isShown());
                });
        tap("Adjust");
        tap("Reset");
        tap("Done");
        tap("Exit mode");
        until(
                "Camera stopped on layout change",
                1500,
                () -> !activity.inMouse() && activity.lastReport == null);
        runner.waitForIdleSync();
        main(() -> assertReachable("Stop"));
        chooseMouse("Mouse mode");
        tap("Stop");
        until("No release after mouse mode", 4500, () -> activity.lastReport != null);
        assertTrue(activity.lastReport.closed);
    }

    @Test
    public void liveMacPreview() {
        Assume.assumeTrue(
                "Opt-in only",
                "yes".equals(args.getString("live")) && "yes".equals(args.getString("link")));
        launch();
        tap("Setup & tests");
        tap("Start camera");
        until("No camera", 5500, () -> control("Turn flashlight on").isEnabled());
        if ("yes".equals(args.getString("torch"))) {
            tap("Turn flashlight on");
            until("No light feedback", 2500, () -> activity.lightOn);
        }
        for (int cycle = 1; cycle <= 2; cycle++) {
            if (cycle > 1) {
                tap("Setup & tests");
                tap("Start camera");
                until(
                        "No camera on reconnect",
                        5500,
                        () -> control("Turn flashlight on").isEnabled());
            }
            tap("Try buttons");
            tap("ADB link");
            status("Link " + cycle + " · camera open, waiting for preview");
            until("No reply from Mac", 24000, () -> control("Unlink") != null);
            status("Mac preview acknowledged");
            SystemClock.sleep(1800);
            tap("Left click");
            tap("Right click");
            touch("↕  Scroll", MotionEvent.ACTION_DOWN, 75);
            touch("↕  Scroll", MotionEvent.ACTION_MOVE, 20);
            touch("↕  Scroll", MotionEvent.ACTION_UP, 20);
            touch("Hold drag", MotionEvent.ACTION_DOWN, 20);
            SystemClock.sleep(280);
            status("Live gestures attempted · drag accepted=" + activity.pad.dragging());
            touch("Hold drag", MotionEvent.ACTION_UP, 20);
            SystemClock.sleep(350);
            tap("Unlink");
            until("Did not release on disconnect", 4500, () -> activity.lastReport != null);
            assertTrue(activity.lastReport.closed);
            status(
                    "Disconnected with "
                            + activity.lastReport.processed
                            + " processed frames, "
                            + activity.lastReport.issues[0]
                            + " tracking");
        }
    }

    private void chooseMouse(String title) {
        tap(title);
        main(
                () -> {
                    View next = control("Continue");
                    if (next != null) assertTrue(next.performClick());
                });
    }

    @Test
    public void liftGuideAndTrackpadWithoutCamera() {
        launch();
        boolean before =
                activity.checkSelfPermission(Manifest.permission.CAMERA)
                        == PackageManager.PERMISSION_GRANTED;
        tap("Setup guide");
        main(
                () -> {
                    assertReachable("Done");
                    java.util.ArrayList<View> descriptions = new java.util.ArrayList<>();
                    activity.getWindow()
                            .getDecorView()
                            .findViewsWithText(
                                    descriptions,
                                    "anything stable that slides easily",
                                    View.FIND_VIEWS_WITH_TEXT);
                    assertEquals(1, descriptions.size());
                    assertFalse(activity.cameraInUse());
                    View toggle = control("Pause");
                    if (toggle != null) assertTrue(toggle.performClick());
                    assertNotNull(control("Replay"));
                });
        tap("Replay");
        tap("Done");
        tap("Trackpad");
        until(
                "Trackpad did not appear",
                2400,
                () -> activity.inTrackpad() && activity.pad.getWidth() > 0);
        assertFalse(activity.cameraInUse());
        assertEquals(
                before,
                activity.checkSelfPermission(Manifest.permission.CAMERA)
                        == PackageManager.PERMISSION_GRANTED);
        trackpadGestures();
        touch("Trackpad surface", MotionEvent.ACTION_DOWN, 180);
        until("No sustained hold", 1400, () -> activity.pad.dragging());
        tap("Done");
        assertFalse(activity.inTrackpad() || activity.pad.dragging() || activity.cameraInUse());
        status(
                "Trackpad gestures and canceled hold · camera permission "
                        + (before ? "granted" : "denied")
                        + " · no capture");
    }

    private void two(int action, float y) {
        main(
                () -> {
                    View v = control("Trackpad surface");
                    MotionEvent.PointerProperties[] ids = {
                        new MotionEvent.PointerProperties(), new MotionEvent.PointerProperties()
                    };
                    MotionEvent.PointerCoords[] coords = {
                        new MotionEvent.PointerCoords(), new MotionEvent.PointerCoords()
                    };
                    for (int i = 0; i < 2; i++) {
                        ids[i].id = i;
                        ids[i].toolType = MotionEvent.TOOL_TYPE_FINGER;
                        coords[i].x = 12 + 180 * i;
                        coords[i].y = y;
                        coords[i].pressure = 1;
                        coords[i].size = .3f;
                    }
                    long t = SystemClock.uptimeMillis();
                    int code =
                            action == MotionEvent.ACTION_MOVE
                                    ? action
                                    : action | (1 << MotionEvent.ACTION_POINTER_INDEX_SHIFT);
                    MotionEvent e =
                            MotionEvent.obtain(
                                    t,
                                    t,
                                    code,
                                    2,
                                    ids,
                                    coords,
                                    0,
                                    0,
                                    1,
                                    1,
                                    0,
                                    0,
                                    android.view.InputDevice.SOURCE_TOUCHSCREEN,
                                    0);
                    v.dispatchTouchEvent(e);
                    e.recycle();
                });
    }

    private void trackpadGestures() {
        String name = "Trackpad surface";
        touch(name, MotionEvent.ACTION_DOWN, 150);
        touch(name, MotionEvent.ACTION_UP, 150);
        assertEquals("Left click", activity.pad.event());
        touch(name, MotionEvent.ACTION_DOWN, 150);
        two(MotionEvent.ACTION_POINTER_DOWN, 150);
        two(MotionEvent.ACTION_POINTER_UP, 150);
        touch(name, MotionEvent.ACTION_UP, 150);
        assertEquals("Right click", activity.pad.event());
        float y = activity.pad.cursorY();
        touch(name, MotionEvent.ACTION_DOWN, 300);
        two(MotionEvent.ACTION_POINTER_DOWN, 300);
        SystemClock.sleep(40);
        two(MotionEvent.ACTION_MOVE, 165);
        two(MotionEvent.ACTION_POINTER_UP, 165);
        touch(name, MotionEvent.ACTION_UP, 165);
        assertTrue(activity.pad.event().contains("Scroll"));
        assertEquals(y, activity.pad.cursorY(), 0);
        touch(name, MotionEvent.ACTION_DOWN, 300);
        SystemClock.sleep(40);
        touch(name, MotionEvent.ACTION_MOVE, 175);
        touch(name, MotionEvent.ACTION_UP, 175);
        assertTrue(activity.pad.cursorY() < y);
        touch(name, MotionEvent.ACTION_DOWN, 160);
        until("Drag never started", 1400, () -> activity.pad.dragging());
        touch(name, MotionEvent.ACTION_MOVE, 260);
        touch(name, MotionEvent.ACTION_UP, 260);
        assertFalse(activity.pad.dragging());
        assertEquals("Dropped", activity.pad.event());
        touch(name, MotionEvent.ACTION_DOWN, 160);
        touch(name, MotionEvent.ACTION_CANCEL, 160);
        assertEquals("Dropped", activity.pad.event());
    }

    @Test
    public void scanVirtualTrackpad() {
        Assume.assumeTrue(
                "Virtual camera only",
                "yes".equals(args.getString("scene"))
                        && android.os.Build.FINGERPRINT.contains("sdk_gphone"));
        launch();
        tap("Trackpad");
        chooseMouse("Pair with Mac");
        until("No camera for trackpad pairing", 4500, activity::isScanning);
        until("QR did not open Trackpad", 18000, () -> activity.inTrackpad() && activity.paired());
        assertFalse(activity.cameraInUse());
        assertFalse(activity.pad.hasImage());
        SystemClock.sleep(1350);
        assertTrue(activity.paired());
        trackpadGestures();
        SystemClock.sleep(350);
        chooseMouse("Mouse mode");
        until("Paired mouse did not open", 7500, () -> activity.inMouse() && activity.paired());
        try {
            until("No optical tracking after Trackpad", 7500, activity::isTracking);
        } catch (AssertionError e) {
            status("Paired=" + activity.paired() + " camera=" + activity.cameraInUse());
            if (activity.lastReport != null) status(activity.lastReport.evidence());
            throw e;
        }
        assertTrue(activity.cameraInUse());
        tap("Trackpad");
        until(
                "Could not return to Trackpad",
                6000,
                () -> activity.inTrackpad() && activity.paired());
        assertTrue(activity.lastReport.closed);
        assertFalse(activity.cameraInUse());
        SystemClock.sleep(800);
        assertTrue(activity.paired());
        touch("Trackpad surface", MotionEvent.ACTION_DOWN, 180);
        until("Paired hold never started", 1400, () -> activity.pad.dragging());
        tap("Disconnect");
        until(
                "Trackpad did not disconnect",
                2200,
                () -> !activity.inTrackpad() && !activity.paired());
        assertFalse(activity.pad.dragging());
        status(
                "Virtual camera · QR to Trackpad → Mouse → Trackpad · closed camera and"
                        + " disconnected during drag");
    }

    @Test
    public void scanVirtualMacCode() {
        Assume.assumeTrue(
                "Virtual camera only",
                "yes".equals(args.getString("scene"))
                        && android.os.Build.FINGERPRINT.contains("sdk_gphone"));
        launch();
        chooseMouse("Pair with Mac");
        until("Scanner not started", 3000, activity::isScanning);
        until(
                "Virtual camera did not pair. Is the QR wall poster in view?",
                14500,
                () -> activity.inMouse() && activity.paired());
        until("No usable surface", 7000, activity::isTracking);
        SystemClock.sleep(1200);
        until("Tracking paused before click", 2600, activity::isTracking);
        tap("Left button");
        tap("Right button");
        until("Tracking paused before scroll", 2600, activity::isTracking);
        touch("Right button", MotionEvent.ACTION_DOWN, 110);
        touch("Right button", MotionEvent.ACTION_MOVE, 25);
        touch("Right button", MotionEvent.ACTION_UP, 25);
        touch("Left button", MotionEvent.ACTION_DOWN, 40);
        until("No drag", 900, () -> activity.pad.dragging());
        touch("Left button", MotionEvent.ACTION_UP, 40);
        SystemClock.sleep(8900);
        tap("Stop");
        until("Scanner→tracking camera not released", 4500, () -> activity.lastReport != null);
        assertTrue(activity.lastReport.closed);
        assertFalse(activity.paired());
        assertTrue(activity.lastReport.processed >= 12);
        status(
                "Virtual camera · QR scan → Wi-Fi → Mouse mode → "
                        + activity.lastReport.processed
                        + " frames → camera released");
    }

    @Test
    public void scannerCancelThenRestart() {
        Assume.assumeTrue("Camera opt-in", "yes".equals(args.getString("scan")));
        launch();
        for (int pass = 0; pass < 2; pass++) {
            chooseMouse("Pair with Mac");
            until(
                    "No scan on pass " + pass,
                    6200,
                    () -> activity.isScanning() && activity.pad.hasImage());
            tap("Cancel");
            until("Scan remained active", 4500, () -> !activity.isScanning());
            main(
                    () -> {
                        assertFalse(activity.pad.hasImage());
                        assertTrue(control("Pair with Mac").isShown());
                        assertFalse(activity.paired());
                    });
        }
    }

    @Test
    public void localClipReplay() throws Exception {
        Assume.assumeTrue(
                "Explicit saved-clip replay only", "yes".equals(args.getString("replay")));
        assertTrue(TestClip.file(context).isFile());
        try (android.media.MediaMetadataRetriever media =
                new android.media.MediaMetadataRetriever()) {
            media.setDataSource(TestClip.file(context).getAbsolutePath());
            int total =
                    Integer.parseInt(
                            media.extractMetadata(
                                    android.media.MediaMetadataRetriever
                                            .METADATA_KEY_VIDEO_FRAME_COUNT));
            int[] rgb = new int[Optics.SIZE];
            byte[] data = new byte[Optics.SIZE];
            Optics optics = new Optics();
            int good = 0, processed = 0;
            double distance = 0;
            for (int start = 0; start < total; start += 24) {
                java.util.List<android.graphics.Bitmap> part =
                        media.getFramesAtIndex(start, Math.min(24, total - start));
                for (android.graphics.Bitmap bitmap : part) {
                    bitmap.getPixels(rgb, 0, 160, 0, 0, 160, 160);
                    for (int i = 0; i < rgb.length; i++) data[i] = (byte) (rgb[i] & 255);
                    bitmap.recycle();
                    Optics.Reading reading =
                            optics.process(data, processed * 10.0 / (total - 1), false, false, 0);
                    if (processed >= total * .6) {
                        if (reading.valid()) good++;
                        distance += reading.length();
                    }
                    processed++;
                }
            }
            assertEquals(total, processed);
            status(
                    "REPLAY · video only, no IMU · "
                            + processed
                            + " frames · "
                            + good
                            + " usable in last 40% · path "
                            + distance);
        }
    }

    @Test
    public void cameraOn() {
        Assume.assumeTrue("Opt-in only", "yes".equals(args.getString("live")));
        assertEquals(
                "Allow Camera in DeskGlide before running the live suite",
                PackageManager.PERMISSION_GRANTED,
                context.checkSelfPermission(Manifest.permission.CAMERA));
        boolean light = "yes".equals(args.getString("torch"));
        boolean strict = "yes".equals(args.getString("strict"));
        launch();
        String lens = args.getString("lens", "CLOSE");
        if (!lens.equals("CLOSE")) main(() -> activity.select(CameraRig.Lens.valueOf(lens)));
        status("LIVE camera on · hold still 6 s, then slide 4 s");
        boolean record = "yes".equals(args.getString("record"));
        if (record) {
            main(() -> activity.begin(true, true));
        } else {
            tap("Setup & tests");
            tap("10s test");
        }
        if (light) {
            until(
                    "No torch on this lens",
                    5000,
                    () -> activity.lastReport != null || control("Turn flashlight on").isEnabled());
            assertNull("Capture stopped before torch", activity.lastReport);
            tap("Turn flashlight on");
            until("Torch did not turn on", 2500, () -> activity.lightOn);
        }
        until("Camera did not stop", 21000, () -> activity.lastReport != null);
        Trial r = activity.lastReport;
        status(r.evidence());
        assertTrue(r.summary(), r.capturePassed());
        assertFalse(activity.lightOn);
        if (light) {
            assertTrue("No torch request applied", r.torchApplied);
            assertTrue("No fired result", r.torchFired);
        }
        if (record) {
            assertTrue(TestArchive.entry(context, r.id).report().isFile());
            assertTrue(TestArchive.entry(context, r.id).clip().isFile());
            assertTrue("Clip missing frames", r.encoded >= 90 && r.encoded <= r.processed);
            assertFalse(TestClip.draft(context).exists());
            try (android.media.MediaMetadataRetriever media =
                    new android.media.MediaMetadataRetriever()) {
                media.setDataSource(TestArchive.entry(context, r.id).clip().getAbsolutePath());
                assertNull(
                        media.extractMetadata(
                                android.media.MediaMetadataRetriever.METADATA_KEY_HAS_AUDIO));
                int duration =
                        Integer.parseInt(
                                media.extractMetadata(
                                        android.media.MediaMetadataRetriever
                                                .METADATA_KEY_DURATION));
                assertTrue(duration >= 9500 && duration <= 11000);
                android.graphics.Bitmap image =
                        media.getFrameAtTime(
                                5000000, android.media.MediaMetadataRetriever.OPTION_CLOSEST);
                assertNotNull("Video not decodable", image);
                assertEquals(160, image.getWidth());
                assertEquals(160, image.getHeight());
                image.recycle();
                status("Private MP4 verified on device · 160×160 · " + duration + " ms · no audio");
            } catch (java.io.IOException e) {
                throw new AssertionError(e);
            }
        } else assertEquals(0, r.encoded);
        if (strict) assertTrue(r.summary(), r.fullPass());
    }

    @Test
    public void liveTorchOffThenBackground() {
        Assume.assumeTrue(
                "Opt-in only",
                "yes".equals(args.getString("live")) && "yes".equals(args.getString("torch")));
        launch();
        tap("Setup & tests");
        tap("Start camera");
        until("Torch unavailable", 5500, () -> control("Turn flashlight on").isEnabled());
        tap("Turn flashlight on");
        until("Flash LED not confirmed", 2200, () -> activity.lightOn && activity.flashFired);
        tap("Turn flashlight off");
        until("Flash LED did not turn off", 2200, () -> !activity.lightOn && !activity.flashFired);
        tap("Turn flashlight on");
        until("Torch did not resume", 2200, () -> activity.lightOn && activity.flashFired);
        main(() -> runner.callActivityOnPause(activity));
        until("Camera not released", 4000, () -> activity.lastReport != null);
        Trial r = activity.lastReport;
        status(
                "Torch on → off → on, activity paused · closed="
                        + r.closed
                        + " · observed off="
                        + r.torchOffObserved);
        assertTrue(r.torchOffObserved);
        assertTrue(r.closed);
        assertFalse(activity.lightOn);
    }
}
