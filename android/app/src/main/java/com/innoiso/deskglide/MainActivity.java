package com.innoiso.deskglide;

import static com.innoiso.deskglide.Controls.*;
import static com.innoiso.deskglide.PadView.*;

import android.Manifest;
import android.annotation.SuppressLint;
import android.app.Activity;
import android.app.AlertDialog;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.graphics.Insets;
import android.net.Uri;
import android.os.Bundle;
import android.os.SystemClock;
import android.provider.Settings;
import android.view.*;
import android.widget.*;

import java.util.Locale;

public final class MainActivity extends Activity {
    private Controls ui;
    private ScrollView scroll;
    private LinearLayout screen, root;
    private Button mode, touch, pair, settings, practice, saved;
    private LinearLayout shortcuts;
    private TrackpadMode trackpad;
    private LiftGuide guide;
    private Runnable guideDestination;
    private boolean pairForTouch, switchingTouch;
    private long switchDeadline;
    private int sampleCount;
    private int focusMM;
    private TextView heading, bottom;
    private LinearLayout cameraRow, settingsRow, toolsRow, footer, clicks, actions;
    private boolean tools, showButtons, scanning, scanPending, connecting, linked;
    private long connectionNumber;
    private String endMessage, homeMessage;
    MouseMode mouse;
    private int padIndex;
    private LinearLayout.LayoutParams normalLayout;
    private boolean wantMouse, exporting;
    private Object backCallback;
    PadView pad;
    private TextView cameraState, hint, stats, detail;
    private Button start, test, lensButton, link, tune, pause, drag, light, record;
    private boolean recording, pendingRecord, preview;
    private AlertDialog player, pointerSettings;
    boolean lightOn, flashFired;
    private CameraRig.Lens lens = CameraRig.Lens.CLOSE;
    private CameraRig rig;
    private MacBridge bridge;
    private Mapping mapping = new Mapping(false, 0);
    private boolean foreground, runningTest, awaitingTest, stopping, clutch, usable, armed;
    private boolean motionAssist = true;
    private int sweep;
    private double rx, ry, ax, ay;
    private long lastFrameMS, lastStatus;
    private int frameCount;
    private double sensitivity = 1;
    Trial lastReport;

    @Override
    protected void onCreate(Bundle state) {
        super.onCreate(state);
        ui = new Controls(this);
        lens =
                CameraRig.Lens.valueOf(
                        state == null
                                ? getPreferences(0).getString("lens", "CLOSE")
                                : state.getString("lens", "CLOSE"));
        motionAssist = getPreferences(0).getBoolean("assist", true);
        sensitivity = getPreferences(0).getFloat("speed", 1);
        getWindow().setDecorFitsSystemWindows(false);
        // Camera stop and the primary actions stay in view, including in split-screen.
        screen = ui.column();
        screen.setBackgroundColor(BG);
        screen.setOnApplyWindowInsetsListener(
                (view, insets) -> {
                    Insets safe =
                            insets.getInsets(
                                    WindowInsets.Type.systemBars()
                                            | WindowInsets.Type.displayCutout());
                    view.setPadding(
                            safe.left + ui.dp(18),
                            safe.top,
                            safe.right + ui.dp(18),
                            safe.bottom + ui.dp(12));
                    return insets;
                });
        scroll = new ScrollView(this);
        scroll.setFillViewport(true);
        scroll.setVerticalScrollBarEnabled(true);
        screen.addView(scroll, new LinearLayout.LayoutParams(-1, 0, 1));
        root = ui.column();
        root.setPadding(0, ui.dp(10), 0, ui.dp(2));
        scroll.addView(root, new ScrollView.LayoutParams(-1, -2));

        LinearLayout header = ui.row();
        ImageView brand = new ImageView(this);
        brand.setImageResource(R.drawable.logo);
        header.addView(brand, new LinearLayout.LayoutParams(ui.dp(40), ui.dp(40)));
        TextView wordmark = ui.text("DeskGlide", 22, WHITE, true);
        wordmark.setLetterSpacing(-.035f);
        ui.item(header, wordmark, 1);
        cameraState = ui.text("●  Camera off", 12, MUTED, true);
        cameraState.setGravity(Gravity.CENTER);
        cameraState.setPadding(ui.dp(12), 0, ui.dp(12), 0);
        cameraState.setBackground(ui.surface(0xFF15202B, 24));
        header.addView(cameraState, new LinearLayout.LayoutParams(-2, ui.dp(32)));
        ui.fill(root, header, 48, 0);

        pad = new PadView(this);
        pad.setMinimumHeight(ui.dp(186));
        normalLayout = new LinearLayout.LayoutParams(-1, 0, 1);
        normalLayout.topMargin = ui.dp(16);
        padIndex = root.getChildCount();
        root.addView(pad, normalLayout);

        heading = ui.text("", 22, WHITE, true);
        heading.setLetterSpacing(-.025f);
        ui.fill(root, heading, -2, 20);
        hint = ui.text("", 15, MUTED, false);
        hint.setLineSpacing(ui.dp(3), 1);
        ui.fill(root, hint, -2, 7);
        detail = ui.text("", 13, MUTED, false);
        ui.fill(root, detail, -2, 6);
        stats = ui.text("No frames yet", 13, MUTED, false);
        ui.fill(root, stats, -2, 6);

        pair = ui.button("Pair with Mac", () -> mouseHelp(this::startScan));
        ui.icon(pair, R.drawable.ic_qr);
        ui.tint(pair, LIME, BG);
        ui.fill(screen, pair, 60, 18);

        cameraRow = ui.row();
        light = ui.button("Flashlight", this::flashlight);
        ui.icon(light, R.drawable.ic_light);
        record = ui.button("Record 10s", this::recordAction);
        ui.item(cameraRow, light, 1);
        ui.item(cameraRow, record, 1);
        saved = ui.button("Saved tests", this::history);
        ui.item(cameraRow, saved, 1);
        ui.fill(root, cameraRow, 52, 15);

        settingsRow = ui.row();
        lensButton = ui.button("Lens", this::chooseLens);
        tune = ui.button("Calibrate", this::tuning);
        test = ui.button("10s test", this::testAction);
        ui.item(settingsRow, lensButton, 1);
        ui.item(settingsRow, tune, 1);
        ui.item(settingsRow, test, 1);
        ui.fill(root, settingsRow, 52, 10);

        // Extra gesture targets are only exposed in the practice panel.
        clicks = ui.row();
        ui.item(clicks, ui.button("Left click", () -> gesture("left", 0)), 1);
        ui.item(clicks, ui.button("Right click", () -> gesture("right", 0)), 1);
        ui.fill(root, clicks, 52, 10);
        actions = ui.row();
        drag = ui.button("Hold drag", () -> {});
        pause = ui.button("Hold lift", () -> {});
        Button wheel = ui.button("↕  Scroll", () -> {});
        hold(drag, true);
        hold(pause, false);
        wheel(wheel);
        ui.item(actions, drag, 1);
        ui.item(actions, wheel, 1);
        ui.item(actions, pause, 1);
        ui.fill(root, actions, 52, 10);

        toolsRow = ui.row();
        practice = ui.button("Try buttons", this::togglePractice);
        link = ui.button("Link Mac", this::toggleLink);
        ui.item(toolsRow, practice, 1);
        ui.item(toolsRow, link, 1);
        ui.fill(root, toolsRow, 50, 10);

        footer = ui.row();
        mode =
                ui.button(
                        "Mouse mode",
                        () -> {
                            if (rig == null) mouseHelp(this::enterMouse);
                            else enterMouse();
                        });
        touch = ui.button("Trackpad", this::enterTrackpad);
        ui.tint(touch, 0xFF203245, BLUE);
        ui.icon(touch, R.drawable.ic_touch);
        ui.icon(mode, R.drawable.ic_mouse);
        settings = ui.button("Setup & tests", this::toggleTools);
        ui.icon(settings, R.drawable.ic_settings);
        start = ui.button("Start camera", this::toggle);
        ui.item(footer, mode, 1);
        ui.item(footer, touch, 1);
        ui.item(footer, start, 1);
        ui.fill(screen, footer, 56, 10);
        shortcuts = ui.row();
        Button setupGuide = ui.button("Setup guide", () -> openGuide(null));
        ui.icon(setupGuide, R.drawable.ic_guide);
        ui.tint(setupGuide, BG, MUTED);
        ui.item(shortcuts, setupGuide, 1);
        ui.item(shortcuts, settings, 1);
        ui.fill(screen, shortcuts, 48, 5);
        bottom = ui.text("Camera frames stay on this phone", 12, MUTED, false);
        bottom.setGravity(Gravity.CENTER);
        ui.fill(screen, bottom, -2, 5);
        FrameLayout stage = new FrameLayout(this);
        stage.addView(screen, new FrameLayout.LayoutParams(-1, -1));
        mouse =
                new MouseMode(
                        this,
                        ui,
                        new MouseMode.Delegate() {
                            public boolean canPress() {
                                return canPressMouse();
                            }

                            public void action(String kind, int amount) {
                                gesture(kind, amount);
                            }

                            public void lift(boolean held) {
                                setClutch(held);
                            }

                            public void trackpad() {
                                switchToTouch();
                            }

                            public void exit() {
                                leaveMouse();
                            }

                            public void stop() {
                                stopMouse();
                            }

                            public void light() {
                                flashlight();
                            }
                        });
        mouse.setOnApplyWindowInsetsListener(
                (v, insets) -> {
                    Insets safe =
                            insets.getInsets(
                                    WindowInsets.Type.systemBars()
                                            | WindowInsets.Type.displayCutout());
                    v.setPadding(
                            safe.left + ui.dp(12),
                            safe.top + ui.dp(6),
                            safe.right + ui.dp(12),
                            safe.bottom + ui.dp(12));
                    return insets;
                });
        mouse.setVisibility(View.GONE);
        stage.addView(mouse, new FrameLayout.LayoutParams(-1, -1));
        trackpad = new TrackpadMode(this, ui, this::touchEvent, this::trackpadPrimary, this::stop);
        guide = new LiftGuide(this, ui, () -> closeGuide(false), () -> closeGuide(true));
        guide.setClickable(true);
        for (View page : new View[] {trackpad, guide}) {
            page.setVisibility(View.GONE);
            page.setOnApplyWindowInsetsListener(
                    (v, insets) -> {
                        Insets safe =
                                insets.getInsets(
                                        WindowInsets.Type.systemBars()
                                                | WindowInsets.Type.displayCutout());
                        v.setPadding(
                                safe.left + ui.dp(18),
                                safe.top,
                                safe.right + ui.dp(18),
                                safe.bottom + ui.dp(12));
                        return insets;
                    });
            stage.addView(page, new FrameLayout.LayoutParams(-1, -1));
        }
        setContentView(stage);
        if (android.os.Build.VERSION.SDK_INT >= 33) {
            android.window.OnBackInvokedCallback callback = this::back;
            backCallback = callback;
            getOnBackInvokedDispatcher()
                    .registerOnBackInvokedCallback(
                            android.window.OnBackInvokedDispatcher.PRIORITY_DEFAULT, callback);
        }
        idle(null);
    }

    private void back() {
        if (guide.getVisibility() == View.VISIBLE) closeGuide(false);
        else if (inTrackpad()) stop();
        else if (inMouse() && mouse.editing()) mouse.edit(false);
        else if (inMouse()) leaveMouse();
        else if (showButtons) togglePractice();
        else if (rig != null || connecting) stop();
        else if (tools) toggleTools();
        else finish();
    }

    // Android 12 fallback. API 33 and up use the OnBackInvokedDispatcher above.
    @SuppressLint("GestureBackNavigation")
    @SuppressWarnings("deprecation")
    @Override
    public void onBackPressed() {
        back();
    }

    @Override
    protected void onDestroy() {
        if (android.os.Build.VERSION.SDK_INT >= 33 && backCallback != null)
            getOnBackInvokedDispatcher()
                    .unregisterOnBackInvokedCallback(
                            (android.window.OnBackInvokedCallback) backCallback);
        super.onDestroy();
    }

    private static void show(View v, boolean visible) {
        v.setVisibility(visible ? View.VISIBLE : View.GONE);
    }

    private void layoutControls() {
        boolean pairing = scanning || connecting;
        boolean live = rig != null && !pairing;
        boolean home = !live && !pairing;
        boolean panel = home && tools;
        boolean check = live && runningTest;
        boolean normal = live && !check;
        boolean buttons = showButtons && (panel || normal);
        boolean sweeping = normal && sweep != 0;
        // Keep the idle setup controls above the fold on small phones.
        show(pad, !panel || buttons || getResources().getConfiguration().screenHeightDp >= 680);
        show(pair, home && !panel);
        show(cameraRow, (panel || live) && !sweeping && !buttons);
        show(light, live);
        show(saved, panel && !TestArchive.list(this).isEmpty());
        show(settingsRow, (normal || panel) && !buttons);
        show(lensButton, panel);
        show(clicks, buttons);
        show(actions, buttons);
        show(toolsRow, (panel || normal) && !sweeping);
        show(link, normal && BuildConfig.DEBUG && (buttons || bridge != null));
        show(mode, (home && !panel) || (normal && !sweeping));
        show(touch, home && !panel);
        show(shortcuts, home);
        // In setup, "Done" lives alongside Start camera. The guide stays accessible.
        if (settings.getParent() != (panel ? footer : shortcuts)) {
            ((ViewGroup) settings.getParent()).removeView(settings);
            if (panel) footer.addView(settings, 0, new LinearLayout.LayoutParams(0, -1, 1));
            else ui.item(shortcuts, settings, 1);
        }
        show(settings, home);
        show(start, panel || live || pairing);
        show(detail, (live && !buttons) || panel || scanning);
        show(
                stats,
                live && !buttons
                        || (home && !panel && lastReport != null && lastReport.frames > 0));
        show(bottom, home && !panel && getResources().getConfiguration().screenHeightDp >= 620);
        ui.title(practice, buttons ? "Hide buttons" : "Try buttons");
        ui.title(settings, tools ? "Done" : "Setup & tests");
        ui.title(mode, "Mouse mode");
        ui.tint(mode, live ? LIME : 0xFF203245, live ? BG : BLUE);
        ui.tint(settings, tools ? 0xFF243851 : BG, tools ? BLUE : MUTED);
        ui.title(link, bridge == null ? "ADB link" : linked ? "Unlink" : "Cancel link");
        if (pairing) {
            ui.title(start, "Cancel");
            ui.tint(start, 0xFF3B242B, ALERT);
        } else if (live) {
            ui.title(start, check ? "Stop test" : bridge != null ? "Disconnect" : "Stop");
            ui.tint(start, 0xFF3B242B, ALERT);
        } else {
            ui.title(start, "Start camera");
            ui.tint(start, LIME, BG);
        }
        if (home) {
            heading.setText(
                    buttons
                            ? "Try the buttons"
                            : panel
                                    ? "Camera setup"
                                    : homeMessage != null ? "Preview paused" : "Slide to point");
            hint.setText(
                    buttons
                            ? "Try clicks, drag, scroll and lift on this preview."
                            : panel
                                    ? lensTip()
                                    : homeMessage != null
                                            ? homeMessage
                                            : "Slide your phone like a mouse, or choose Trackpad to"
                                                    + " point with a finger.");
            detail.setText(
                    buttons
                            ? "Camera stays off"
                            : "Choose a lens, adjust speed or test the surface.");
        }
        pad.setMinimumHeight(ui.dp(pairing ? 242 : buttons ? 152 : panel ? 166 : live ? 168 : 142));
        for (LinearLayout row :
                new LinearLayout[] {footer, shortcuts, toolsRow, cameraRow, settingsRow})
            ui.trim(row);
        scroll.scrollTo(0, 0);
        root.requestLayout();
    }

    private void toggleTools() {
        if (rig != null || connecting || scanning) return;
        tools = !tools;
        showButtons = false;
        release();
        layoutControls();
    }

    private void togglePractice() {
        release();
        if (clutch) setClutch(false);
        showButtons = !showButtons;
        if (preview) recordAction();
        layoutControls();
    }

    private String lensTip() {
        return switch (lens) {
            case FRONT ->
                    "Slide the phone under a fixed overhead pattern. Keep the front lens clear.";
            case CLOSE ->
                    "Raise the phone 2–3 cm above a printed page with anything stable that slides"
                        + " easily. Go higher if it’s blurry.";
            case MAIN ->
                    "Raise the lens until the printed pattern is in focus. Add light from the"
                            + " side.";
        };
    }

    private void mouseHelp(Runnable next) {
        if (lens != CameraRig.Lens.FRONT && !getPreferences(0).getBoolean("seenLiftGuide", false))
            openGuide(next);
        else next.run();
    }

    private void openGuide(Runnable next) {
        if (rig != null || scanning || connecting || stopping) return;
        if (inTrackpad()) trackpad.surface.cancel();
        release();
        guideDestination = next;
        show(screen, false);
        screen.setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS);
        trackpad.setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS);
        guide.open(next != null);
        show(guide, true);
        guide.requestApplyInsets();
    }

    private void closeGuide(boolean accepted) {
        Runnable next = guideDestination;
        guideDestination = null;
        show(guide, false);
        if (!inTrackpad()) show(screen, true);
        screen.setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_AUTO);
        trackpad.setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_AUTO);
        if (accepted) {
            getPreferences(0).edit().putBoolean("seenLiftGuide", true).apply();
            if (foreground && next != null) next.run();
        }
    }

    boolean inTrackpad() {
        return trackpad != null && trackpad.getVisibility() == View.VISIBLE;
    }

    boolean cameraInUse() {
        return rig != null;
    }

    private void enterTrackpad() {
        if (!foreground || rig != null || inTrackpad() || stopping || connecting) return;
        release();
        switchDeadline = 0;
        tools = showButtons = clutch = wantMouse = usable = false;
        sweep = 0;
        pad.clearMonitor();
        root.removeView(pad);
        show(screen, false);
        show(trackpad, true);
        trackpad.requestApplyInsets();
        trackpad.show(pad, linked, armed);
        pad.center();
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        if (linked && bridge != null) bridge.touch(0, 0, ++sampleCount, false);
    }

    private void leaveTrackpad() {
        if (!inTrackpad()) return;
        trackpad.hide(pad);
        release();
        show(trackpad, false);
        root.addView(pad, padIndex, normalLayout);
        show(screen, true);
        screen.requestApplyInsets();
        getWindow().clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
    }

    private void touchEvent(String kind, double x, double y) {
        if (!inTrackpad() || (!foreground && !kind.equals("up"))) return;
        if (kind.equals("frame")) {
            pad.move(x, y);
            if (bridge != null) bridge.touch(x, y, ++sampleCount, false);
        } else gesture(kind, (int) y);
    }

    private void trackpadPrimary() {
        if (!inTrackpad()) return;
        if (!linked) {
            leaveTrackpad();
            pairForTouch = true;
            startScan();
        } else {
            mouseHelp(
                    () -> {
                        if (!inTrackpad() || bridge == null || !foreground) return;
                        leaveTrackpad();
                        switchDeadline = SystemClock.elapsedRealtime() + 4000;
                        bridge.touch(0, 0, ++sampleCount, true);
                        wantMouse = true;
                        begin(false);
                    });
        }
    }

    private void switchToTouch() {
        if (!inMouse() || rig == null || stopping || runningTest) return;
        leaveMouse();
        release();
        gesture("pause", 0);
        switchingTouch = stopping = true;
        usable = false;
        switchDeadline = SystemClock.elapsedRealtime() + 4000;
        cameraState.setText("●  Stopping…");
        active(start, false);
        rig.stop();
    }

    private void startScan() {
        if (rig != null || connecting || stopping) return;
        wantMouse = false;
        scanPending = true;
        requestStart(false);
    }

    private void scan() {
        scanPending = false;
        if (!foreground || rig != null) return;
        scanning = true;
        stopping = false;
        lastReport = null;
        tools = showButtons = false;
        getWindow()
                .addFlags(
                        WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
                                | WindowManager.LayoutParams.FLAG_SECURE);
        pad.scanning(true);
        heading.setText("Scan the Mac code");
        hint.setText(
                "On your Mac, open DeskGlide and choose Pair phone. Fit the code inside the"
                        + " square.");
        detail.setText("Both devices need the same Wi-Fi network.");
        cameraState.setText("●  Starting…");
        cameraState.setTextColor(BLUE);
        rig =
                new CameraRig(
                        this,
                        CameraRig.Lens.MAIN,
                        getDisplay().getRotation() * 90,
                        false,
                        new CameraRig.Listener() {
                            private PairingCode code;

                            @Override
                            public void opened(CameraRig.Info info) {
                                if (!foreground || stopping) return;
                                cameraState.setText("●  Camera on");
                                cameraState.setTextColor(LIME);
                            }

                            @Override
                            public void frame(CameraRig.Frame f) {}

                            @Override
                            public void view(byte[] data, int rotation) {
                                if (foreground && scanning && !stopping)
                                    pad.monitor(data, rotation);
                            }

                            @Override
                            public void scanned(PairingCode result) {
                                if (foreground && scanning && !stopping && code == null)
                                    code = result;
                            }

                            @Override
                            public void stopped(Trial report) {
                                boolean accepted =
                                        foreground
                                                && !stopping
                                                && code != null
                                                && report.error == null
                                                && report.closed;
                                rig = null;
                                stopping = scanning = false;
                                pad.scanning(false);
                                pad.clearMonitor();
                                getWindow().clearFlags(WindowManager.LayoutParams.FLAG_SECURE);
                                if (accepted) join(code);
                                else {
                                    getWindow()
                                            .clearFlags(
                                                    WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
                                    idle(
                                            report.closed
                                                    ? report.error
                                                    : "Camera release unconfirmed. Check the camera"
                                                            + " indicator.");
                                }
                                code = null;
                            }
                        });
        layoutControls();
        rig.scan();
    }

    private MacBridge newLink() {
        long session = ++connectionNumber;
        sampleCount = 0;
        MacBridge result =
                new MacBridge(
                        this,
                        (text, control, ended) -> {
                            if (bridge == null || session != connectionNumber) return;
                            if (ended) {
                                if (rig == null) {
                                    disconnect();
                                    idle(text);
                                } else {
                                    endMessage = text;
                                    stop();
                                }
                                return;
                            }
                            if (armed != control) {
                                mouse.cancel();
                                trackpad.surface.cancel();
                                release();
                            }
                            if (control && pointerSettings != null) pointerSettings.dismiss();
                            armed = control;
                            linked = true;
                            if (connecting) {
                                connecting = false;
                                if (!foreground) {
                                    disconnect();
                                    idle(null);
                                    return;
                                }
                                if (pairForTouch) {
                                    pairForTouch = false;
                                    enterTrackpad();
                                } else {
                                    wantMouse = true;
                                    begin(false);
                                }
                            }
                            if (inTrackpad()) trackpad.show(pad, true, control);
                            pad.mode(text.toUpperCase(Locale.US));
                            ui.title(link, "Unlink");
                            refreshMouse();
                        });
        result.onTicket =
                () -> {
                    if (!foreground || bridge != result || !linked) return;
                    if (inTrackpad()) result.touch(0, 0, ++sampleCount, false);
                    else if (SystemClock.elapsedRealtime() < switchDeadline)
                        result.touch(0, 0, ++sampleCount, true);
                };
        return result;
    }

    private void join(PairingCode code) {
        connecting = true;
        cameraState.setText("●  Camera off");
        cameraState.setTextColor(MUTED);
        heading.setText("Connecting to Mac…");
        hint.setText("Keep DeskGlide open on both devices.");
        pad.mode("PAIRING");
        layoutControls();
        bridge = newLink();
        bridge.start(code);
    }

    boolean paired() {
        return linked;
    }

    boolean isTracking() {
        return usable;
    }

    boolean isScanning() {
        return scanning;
    }

    @Override
    protected void onResume() {
        super.onResume();
        foreground = true;
    }

    @Override
    protected void onPause() {
        foreground = false;
        if (guide.getVisibility() == View.VISIBLE) closeGuide(false);
        if (player != null) player.dismiss();
        if (pointerSettings != null) pointerSettings.dismiss();
        stop();
        super.onPause();
    }

    @Override
    protected void onSaveInstanceState(Bundle out) {
        out.putString("lens", lens.name());
        super.onSaveInstanceState(out);
    }

    private void stopMouse() {
        leaveMouse();
        stop();
    }

    boolean inMouse() {
        return mouse != null && mouse.getVisibility() == View.VISIBLE;
    }

    private void enterMouse() {
        if (inMouse() || scanning || connecting || stopping || runningTest || sweep != 0) return;
        if (rig == null) {
            wantMouse = true;
            requestStart(false);
            return;
        }
        release();
        if (preview) recordAction();
        mouse.edit(false);
        screen.setVisibility(View.GONE);
        mouse.setVisibility(View.VISIBLE);
        mouse.requestApplyInsets();
        mouse.flashlight(lightOn, light.isEnabled());
        refreshMouse();
    }

    private void leaveMouse() {
        wantMouse = false;
        if (!inMouse()) return;
        mouse.edit(false);
        mouse.cancel();
        release();
        mouse.setVisibility(View.GONE);
        screen.setVisibility(View.VISIBLE);
        screen.requestApplyInsets();
        showButtons = false;
        layoutControls();
    }

    @Override
    public void onWindowFocusChanged(boolean hasFocus) {
        super.onWindowFocusChanged(hasFocus);
        if (!hasFocus && mouse != null) {
            mouse.cancel();
            trackpad.surface.cancel();
            release();
            if (clutch && !mouse.editing()) setClutch(false);
        }
    }

    private void refreshMouse() {
        if (!inMouse()) return;
        String connection =
                bridge == null
                        ? "Local"
                        : armed ? "MAC CONTROL" : linked ? "Mac preview" : "Connecting";
        mouse.display(
                cameraState.getText() + "   ·   " + connection,
                usable ? "Hold both buttons to reposition" : hint.getText().toString(),
                armed);
    }

    private void setClutch(boolean down) {
        clutch = down;
        if (down) {
            release();
            gesture("pause", 0);
        }
        if (rig != null) {
            usable = false;
            rig.clutch(down);
        }
        holdStyle(pause, down);
    }

    private String lensName() {
        return switch (lens) {
            case CLOSE -> "Close-up";
            case FRONT -> "Front";
            case MAIN -> "Main";
        };
    }

    private void flashlight() {
        if (rig == null || stopping) return;
        release();
        usable = false;
        if (bridge != null) bridge.send("pause", 0, 0, 0, 0, 0, 0);
        active(light, false);
        mouse.flashlight(lightOn, false);
        ui.title(light, "Changing…");
        rig.flashlight(!lightOn);
    }

    private void showLight(boolean on, boolean available) {
        lightOn = on;
        ui.title(light, on ? "Light on" : "Flashlight");
        light.setContentDescription(on ? "Turn flashlight off" : "Turn flashlight on");
        ui.tint(light, on ? 0xFFFFDB80 : PANEL, on ? BG : WHITE);
        active(light, available);
        mouse.flashlight(on, available);
    }

    private void idle(String message) {
        leaveMouse();
        leaveTrackpad();
        if (guide.getVisibility() == View.VISIBLE) closeGuide(false);
        pairForTouch = false;
        switchingTouch = false;
        switchDeadline = 0;
        homeMessage = message;
        scanPending = scanning = connecting = false;
        getWindow().clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        active(mode, true);
        showLight(false, false);
        flashFired = false;
        ui.title(start, "Start camera");
        ui.tint(start, LIME, BG);
        ui.title(record, "Record 10s");
        active(record, true);
        preview = false;
        pendingRecord = false;
        pad.clearMonitor();
        getWindow().clearFlags(WindowManager.LayoutParams.FLAG_SECURE);
        ui.title(test, "10s test");
        ui.title(lensButton, lensName() + " ▾");
        ui.title(tune, "Calibrate");
        ui.title(link, "Link Mac");
        active(lensButton, true);
        active(test, true);
        active(tune, true);
        active(start, true);
        cameraState.setText("●  Camera off");
        cameraState.setTextColor(MUTED);
        stats.setText("");
        pad.mode("CURSOR PREVIEW");
        layoutControls();
    }

    private void active(Button b, boolean enabled) {
        b.setEnabled(enabled);
        b.setAlpha(enabled ? 1f : .45f);
    }

    private void chooseLens() {
        if (rig != null) return;
        new AlertDialog.Builder(this)
                .setTitle("Tracking lens")
                .setItems(
                        new String[] {
                            "Close · shortest rear focus",
                            "Front · track a pattern overhead",
                            "Main · longer rear focus"
                        },
                        (d, i) -> {
                            select(CameraRig.Lens.values()[i]);
                        })
                .show();
    }

    void select(CameraRig.Lens choice) {
        if (rig != null) return;
        lens = choice;
        getPreferences(0).edit().putString("lens", choice.name()).apply();
        mapping = new Mapping(lens == CameraRig.Lens.FRONT, 0);
        idle(null);
    }

    private void toggle() {
        if (rig == null && !connecting) requestStart(false);
        else stop();
    }

    private void testAction() {
        if (rig == null) requestStart(true);
        else if (sweep != 0) {
            sweep = 0;
            ui.title(tune, "Calibrate");
            ui.title(test, "Recenter");
            pad.center();
            layoutControls();
        } else pad.center();
    }

    private void recordAction() {
        if (rig != null) {
            preview = !preview;
            rig.view(preview);
            if (preview) getWindow().addFlags(WindowManager.LayoutParams.FLAG_SECURE);
            else {
                pad.clearMonitor();
                getWindow().clearFlags(WindowManager.LayoutParams.FLAG_SECURE);
            }
            ui.title(record, preview ? "Cursor" : "Lens view");
            if (!runningTest)
                pad.mode(
                        preview
                                ? "LIVE CAMERA CROP"
                                : bridge == null
                                        ? "ON-SCREEN PREVIEW"
                                        : armed ? "MAC CONTROL" : "MAC PREVIEW");
            return;
        }
        new AlertDialog.Builder(this)
                .setTitle("Record a 10-second test")
                .setMessage(
                        "Save the 160 × 160 grayscale tracking view and results on this phone. No"
                                + " audio or upload. Review or delete them in Saved tests.\n\n"
                                + "Hold still for 6 seconds, then slide for 4. Tap Flashlight if"
                                + " needed.")
                .setNegativeButton("Cancel", null)
                .setPositiveButton(
                        "Record",
                        (d, i) -> {
                            pendingRecord = true;
                            requestStart(true);
                        })
                .show();
    }

    private void history() {
        java.util.List<TestArchive.Entry> entries = TestArchive.list(this);
        if (entries.isEmpty()) {
            toast("Run a 10s test or record a clip first.");
            return;
        }
        String[] titles = entries.stream().map(TestArchive.Entry::title).toArray(String[]::new);
        new AlertDialog.Builder(this)
                .setTitle("Saved tests")
                .setItems(
                        titles,
                        (d, index) -> {
                            TestArchive.Entry item = entries.get(index);
                            AlertDialog.Builder details =
                                    new AlertDialog.Builder(this)
                                            .setTitle(item.title())
                                            .setMessage(item.read())
                                            .setPositiveButton("Done", null)
                                            .setNegativeButton(
                                                    "Delete",
                                                    (a, i) ->
                                                            new AlertDialog.Builder(this)
                                                                    .setTitle("Delete this test?")
                                                                    .setMessage(
                                                                            item.clip().isFile()
                                                                                    ? "The recording"
                                                                                          + " and report"
                                                                                          + " will"
                                                                                          + " be removed"
                                                                                          + " from"
                                                                                          + " this"
                                                                                          + " phone."
                                                                                    : "The report"
                                                                                          + " will"
                                                                                          + " be removed"
                                                                                          + " from"
                                                                                          + " this"
                                                                                          + " phone.")
                                                                    .setNegativeButton(
                                                                            "Cancel", null)
                                                                    .setPositiveButton(
                                                                            "Delete",
                                                                            (b, j) -> {
                                                                                toast(
                                                                                        item
                                                                                                        .delete()
                                                                                                ? "Test deleted"
                                                                                                : "Could"
                                                                                                      + " not delete"
                                                                                                      + " this"
                                                                                                      + " test");
                                                                                layoutControls();
                                                                            })
                                                                    .show());
                            if (item.clip().isFile())
                                details.setNeutralButton("Watch", (a, i) -> review(item.clip()));
                            details.show();
                        })
                .setNegativeButton("Close", null)
                .setPositiveButton("Export tests", (d, i) -> chooseExport(entries))
                .show();
    }

    private void chooseExport(java.util.List<TestArchive.Entry> items) {
        if (exporting) {
            toast("Saving tests…");
            return;
        }
        long videos = items.stream().filter(entry -> entry.clip().isFile()).count();
        long reports = items.stream().filter(entry -> entry.report().isFile()).count();
        AlertDialog.Builder options =
                new AlertDialog.Builder(this)
                        .setTitle("Save to Downloads?")
                        .setMessage(
                                reports
                                        + " reports  ·  "
                                        + videos
                                        + " recordings\n\n"
                                        + "Save a ZIP on this phone. Files in Downloads are outside"
                                        + " the app and stay there when you delete a test. Only"
                                        + " include recordings if you want a copy of the camera"
                                        + " view.")
                        .setNegativeButton("Cancel", null);
        if (reports > 0) options.setPositiveButton("Reports only", (d, i) -> export(items, false));
        if (videos > 0) options.setNeutralButton("Include video", (d, i) -> export(items, true));
        options.show();
    }

    private void export(java.util.List<TestArchive.Entry> items, boolean video) {
        exporting = true;
        active(saved, false);
        android.content.Context app = getApplicationContext();
        new Thread(
                        () -> {
                            String result;
                            try {
                                TestExport.save(app, items, video);
                                result = "ZIP saved in Downloads";
                            } catch (java.io.IOException | RuntimeException e) {
                                result = "Could not save. Check available storage.";
                            }
                            String notice = result;
                            runOnUiThread(
                                    () -> {
                                        exporting = false;
                                        if (isDestroyed() || isFinishing()) return;
                                        active(saved, true);
                                        toast(notice);
                                    });
                        },
                        "DeskGlide export")
                .start();
    }

    void review(java.io.File file) {
        if (!file.isFile() || rig != null || !foreground) return;
        player = ClipReview.show(this, ui, file);
    }

    private void requestStart(boolean trial) {
        if (checkSelfPermission(Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED) {
            if (scanPending) scan();
            else begin(trial);
        } else {
            awaitingTest = trial;
            requestPermissions(new String[] {Manifest.permission.CAMERA}, 143);
        }
    }

    @Override
    public void onRequestPermissionsResult(int code, String[] permissions, int[] results) {
        super.onRequestPermissionsResult(code, permissions, results);
        if (code != 143) return;
        if (results.length == 1 && results[0] == PackageManager.PERMISSION_GRANTED) {
            pad.post(
                    () -> {
                        if (foreground) {
                            if (scanPending) scan();
                            else begin(awaitingTest);
                        }
                    });
        } else {
            tools = showButtons = false;
            idle("Camera access is off. You can still try Trackpad on this phone.");
            new AlertDialog.Builder(this)
                    .setTitle("Camera access is off")
                    .setMessage(
                            "Allow Camera under Permissions to scan the Mac code or track a"
                                + " surface. Frames stay on this phone. Only Record saves a clip.")
                    .setPositiveButton(
                            "App settings",
                            (d, i) ->
                                    startActivity(
                                            new Intent(
                                                    Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                                    Uri.parse("package:" + getPackageName()))))
                    .setNegativeButton("Close", null)
                    .show();
        }
    }

    void begin(boolean trial) {
        begin(trial, trial && pendingRecord);
    }

    void begin(boolean trial, boolean saveClip) {
        pendingRecord = false;
        if (!foreground || rig != null || inTrackpad()) return;
        runningTest = trial;
        endMessage = null;
        tools = showButtons = false;
        heading.setText(
                trial && saveClip
                        ? "Recording test"
                        : trial ? "Camera test" : "Finding the surface");
        active(mode, !trial);
        recording = trial && saveClip;
        preview = recording;
        if (preview) getWindow().addFlags(WindowManager.LayoutParams.FLAG_SECURE);
        ui.title(record, preview ? "Cursor" : "Lens view");
        lastReport = null;
        stopping = usable = clutch = false;
        sweep = frameCount = 0;
        lastFrameMS = lastStatus = 0;
        pad.center();
        release();
        ui.title(start, trial ? "Stop test" : "Stop camera");
        ui.tint(start, ALERT, BG);
        active(test, !trial);
        active(lensButton, false);
        active(tune, !trial);
        if (!trial) ui.title(test, "Recenter");
        cameraState.setText("●  Starting…");
        cameraState.setTextColor(BLUE);
        hint.setText("Finding the camera…");
        detail.setText("Keep the phone flat, screen up.");
        stats.setText("Waiting for the first frame");
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        int degrees = getDisplay().getRotation() * 90;
        rig =
                new CameraRig(
                        this,
                        lens,
                        degrees,
                        trial,
                        new CameraRig.Listener() {
                            @Override
                            public void opened(CameraRig.Info info) {
                                if (stopping) return;
                                showLight(false, info.light());
                                focusMM = info.minimumMM();
                                restoreMapping(focusMM);
                                cameraState.setText(recording ? "●  Recording" : "●  Camera on");
                                cameraState.setTextColor(recording ? ALERT : LIME);
                                detail.setText(info.detail());
                                if (wantMouse) {
                                    wantMouse = false;
                                    enterMouse();
                                }
                                pad.mode(
                                        recording
                                                ? "RECORDING · TRACKER CROP"
                                                : trial
                                                        ? "CAMERA TEST"
                                                        : armed
                                                                ? "MAC CONTROL"
                                                                : linked
                                                                        ? "MAC PREVIEW"
                                                                        : "CURSOR PREVIEW");
                            }

                            @Override
                            public void frame(CameraRig.Frame f) {
                                receive(f);
                            }

                            @Override
                            public void view(byte[] data, int rotation) {
                                if (foreground && !stopping && preview) pad.monitor(data, rotation);
                            }

                            @Override
                            public void stopped(Trial report) {
                                done(report);
                            }

                            @Override
                            public void light(boolean on, boolean fired) {
                                if (stopping || rig == null) return;
                                flashFired = fired;
                                showLight(on, true);
                            }
                        });
        if (!motionAssist) rig.motionAssist(false);
        rig.view(preview);
        layoutControls();
        rig.start(recording);
    }

    private void receive(CameraRig.Frame f) {
        long now = SystemClock.elapsedRealtime();
        if (!foreground || stopping || rig == null || now - f.capturedMS() > 180) return;
        switchDeadline = 0;
        frameCount = f.count();
        lastFrameMS = f.capturedMS();
        Optics.Reading r = f.reading();
        usable = r.valid() && !clutch && sweep == 0;
        if (!usable) {
            if (inMouse()) mouse.trackingLost();
            release();
        }
        if (r.valid() && sweep == 1) {
            rx += r.x();
            ry += r.y();
        }
        if (r.valid() && sweep == 2) {
            ax += r.x();
            ay += r.y();
        }
        Mapping.Move move = usable ? mapping.map(r.x(), r.y()) : new Mapping.Move(0, 0);
        if (move.x() != 0 || move.y() != 0) {
            if (inMouse()) mouse.moving();
            pad.move(move.x(), move.y());
        }
        int confidence = (int) Math.max(0, Math.min(100, Math.round(r.confidence() * 100)));
        if (bridge != null)
            bridge.send(
                    "frame",
                    move.x(),
                    move.y(),
                    sweep != 0 || clutch ? Optics.PAUSED : r.issue(),
                    ++sampleCount,
                    (int) Math.min(240, Math.round(f.fps())),
                    confidence);
        if (now - lastStatus < 100) return;
        lastStatus = now;
        String guidance = Optics.HINTS[r.issue()];
        if (r.issue() == Optics.CALIBRATE) guidance += "  ·  " + r.calibration() + "%";
        if (r.issue() == Optics.CALIBRATE && r.calibration() == 0 && f.seconds() > 2)
            guidance = "Waiting for a steady surface · check Lens view";
        if (r.valid()) guidance = "Slide the phone flat. Hold both mouse buttons to reposition.";
        if (r.issue() == Optics.DARK && !lightOn && light.isEnabled())
            guidance = "Too dark · tap Flashlight or add side light.";
        if (sweep != 0 && r.valid())
            guidance =
                    sweep == 1
                            ? "Slide 5 cm right, then tap Next."
                            : "Slide 5 cm away, then tap Finish.";
        if (runningTest)
            guidance =
                    Trial.prompt(f.seconds())
                            + "  ·  "
                            + (int) Math.ceil(10 - f.seconds())
                            + "s\n"
                            + Optics.HINTS[r.issue()];
        heading.setText(
                runningTest
                        ? (recording ? "Recording test" : "Camera check")
                        : armed
                                ? "Mac control on"
                                : sweep != 0
                                        ? "Learn directions"
                                        : r.valid()
                                                ? linked ? "Mac preview" : "Tracking"
                                                : clutch
                                                        ? "Repositioning"
                                                        : r.issue() == Optics.CALIBRATE
                                                                        || r.issue()
                                                                                == Optics.SETTLE
                                                                ? "Getting ready"
                                                                : "Check the surface");
        hint.setText(guidance);
        stats.setText(
                String.format(
                        Locale.US,
                        "%d fps   ·   %d frames\nLight %.0f / 255   ·   Match %d%%",
                        Math.round(f.fps()),
                        frameCount,
                        r.light(),
                        confidence));
        refreshMouse();
    }

    void stop() {
        if (switchingTouch) {
            switchingTouch = false;
            switchDeadline = 0;
            disconnect();
        }
        if (stopping) return;
        if (inTrackpad()) {
            leaveTrackpad();
            disconnect();
            idle(null);
            return;
        }
        if (rig == null) {
            if (bridge != null || connecting) {
                disconnect();
                idle(null);
            }
            return;
        }
        stopping = true;
        usable = false;
        leaveMouse();
        release();
        disconnect();
        pad.clearMonitor();
        clutch = false;
        sweep = 0;
        holdStyle(pause, false);
        cameraState.setText("●  Stopping…");
        active(start, false);
        active(light, false);
        rig.stop();
        getWindow().clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
    }

    private void done(Trial report) {
        release();
        if (switchingTouch && foreground && report.closed && report.error == null) {
            rig = null;
            stopping = switchingTouch = usable = false;
            lastReport = report;
            showLight(false, false);
            enterTrackpad();
            return;
        }
        disconnect();
        getWindow().clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        boolean show = runningTest && !stopping && foreground && !isFinishing() && !isDestroyed();
        if (runningTest) {
            if (stopping && report.error == null && report.seconds < 9.9)
                report.error = "Stopped early. This test is incomplete.";
            try {
                TestArchive.save(this, report);
            } catch (java.io.IOException ignored) {
                if (foreground) toast("Could not save the report");
            }
        }
        if (BuildConfig.DEBUG && runningTest) {
            // ADB test evidence, overwritten on each timed test. No image or coordinates.
            try (java.io.FileOutputStream file = openFileOutput("last-test.txt", MODE_PRIVATE)) {
                file.write(report.evidence().getBytes(java.nio.charset.StandardCharsets.UTF_8));
            } catch (java.io.IOException ignored) {
            }
        }
        lastReport = report;
        rig = null;
        stopping = runningTest = usable = false;
        idle(report.error != null ? report.error : endMessage);
        endMessage = null;
        if (!report.closed) {
            cameraState.setText("Check camera");
            cameraState.setTextColor(ALERT);
        }
        stats.setText(
                String.format(
                        Locale.US,
                        "%d frames  ·  %.1f fps  ·  %s",
                        report.frames,
                        report.fps(),
                        report.closed ? "Released" : "Check camera"));
        if (show) {
            AlertDialog.Builder b =
                    new AlertDialog.Builder(this)
                            .setTitle(report.fullPass() ? "Camera check passed" : "Camera results")
                            .setMessage(report.summary())
                            .setPositiveButton("Done", null);
            if (report.encoded > 0)
                b.setNeutralButton(
                        "Review", (d, i) -> review(TestArchive.entry(this, report.id).clip()));
            b.show();
        }
    }

    private void toggleLink() {
        if (!BuildConfig.DEBUG) return;
        if (bridge != null) {
            stop();
            return;
        }
        if (rig == null || scanning || runningTest || stopping || sweep != 0) return;
        bridge = newLink();
        pad.mode("WAITING FOR MAC VIA ADB");
        layoutControls();
        bridge.startDebug();
    }

    private void disconnect() {
        connectionNumber++;
        linked = connecting = false;
        MacBridge old = bridge;
        bridge = null;
        armed = false;
        if (old != null) old.stop();
    }

    private void toast(String message) {
        Toast.makeText(this, message, Toast.LENGTH_SHORT).show();
    }

    private void release() {
        if (pad.dragging()) gesture("up", 0);
        holdStyle(drag, false);
    }

    private boolean canPressMouse() {
        return foreground
                && !stopping
                && sweep == 0
                && !clutch
                && (rig == null || (usable && SystemClock.elapsedRealtime() - lastFrameMS <= 250));
    }

    private void gesture(String kind, int amount) {
        boolean safety = kind.equals("pause") || kind.equals("up");
        if (!safety && !canPressMouse()) return;
        if (!safety && pad.dragging()) return;
        pad.action(kind, amount);
        if (bridge != null) bridge.send(kind, 0, amount, 0, 0, 0, 0);
    }

    private void holdStyle(Button button, boolean on) {
        if (button.isSelected() == on) return;
        button.setSelected(on);
        ui.tint(button, on ? BLUE : PANEL, on ? BG : WHITE);
    }

    @SuppressLint("ClickableViewAccessibility")
    private void hold(Button b, boolean isDrag) {
        b.setOnTouchListener(
                (v, e) -> {
                    boolean down = e.getActionMasked() == MotionEvent.ACTION_DOWN;
                    boolean end =
                            e.getActionMasked() == MotionEvent.ACTION_UP
                                    || e.getActionMasked() == MotionEvent.ACTION_CANCEL;
                    if (!down && !end) return true;
                    v.getParent().requestDisallowInterceptTouchEvent(down);
                    if (isDrag) {
                        gesture(down ? "drag" : "up", 0);
                        holdStyle(b, pad.dragging());
                    } else {
                        setClutch(down);
                    }
                    return true;
                });
    }

    @SuppressLint("ClickableViewAccessibility")
    private void wheel(Button wheel) {
        wheel.setOnTouchListener(
                new View.OnTouchListener() {
                    float last;

                    @Override
                    public boolean onTouch(View v, MotionEvent e) {
                        switch (e.getActionMasked()) {
                            case MotionEvent.ACTION_DOWN -> {
                                last = e.getY();
                                v.getParent().requestDisallowInterceptTouchEvent(true);
                                holdStyle(wheel, true);
                            }
                            case MotionEvent.ACTION_MOVE -> {
                                int delta = Math.round((last - e.getY()) / ui.dp(1));
                                if (delta != 0) {
                                    gesture("scroll", Math.min(80, Math.max(-80, delta)));
                                    last = e.getY();
                                }
                            }
                            case MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                                holdStyle(wheel, false);
                                v.getParent().requestDisallowInterceptTouchEvent(false);
                            }
                        }
                        return true;
                    }
                });
    }

    private String axisKey() {
        return "axis." + lens.name() + "." + getDisplay().getRotation() + ".";
    }

    private void restoreMapping(int minimumMM) {
        android.content.SharedPreferences prefs = getPreferences(0);
        String k = axisKey();
        mapping = new Mapping(lens == CameraRig.Lens.FRONT, minimumMM);
        mapping.sensitivity = sensitivity;
        if (prefs.contains(k + "rx"))
            mapping.learn(
                    prefs.getFloat(k + "rx", 0),
                    prefs.getFloat(k + "ry", 0),
                    prefs.getFloat(k + "ax", 0),
                    prefs.getFloat(k + "ay", 0));
        mapping.reverseX = prefs.getBoolean(k + "x", false);
        mapping.reverseY = prefs.getBoolean(k + "y", false);
    }

    private void persistAxes() {
        String k = axisKey();
        getPreferences(0)
                .edit()
                .putFloat(k + "rx", (float) rx)
                .putFloat(k + "ry", (float) ry)
                .putFloat(k + "ax", (float) ax)
                .putFloat(k + "ay", (float) ay)
                .putBoolean(k + "x", false)
                .putBoolean(k + "y", false)
                .apply();
    }

    private void restoreDefaults() {
        String k = axisKey();
        getPreferences(0)
                .edit()
                .remove(k + "rx")
                .remove(k + "ry")
                .remove(k + "ax")
                .remove(k + "ay")
                .remove(k + "x")
                .remove(k + "y")
                .apply();
        restoreMapping(focusMM);
        pad.center();
        toast("Default directions restored");
    }

    private void tuning() {
        release();
        if (sweep != 0) {
            if (sweep == 1) {
                sweep = 2;
                ui.title(tune, "Finish");
            } else {
                boolean learned = mapping.learn(rx, ry, ax, ay);
                if (learned) persistAxes();
                toast(learned ? "Axes calibrated" : "Sweeps unclear. Prior settings kept.");
                sweep = 0;
                ui.title(tune, "Calibrate");
                ui.title(test, "Recenter");
                pad.center();
                layoutControls();
            }
            return;
        }
        if (bridge != null && armed) {
            toast("Switch the Mac to preview before calibration.");
            return;
        }
        LinearLayout content = ui.column();
        content.setPadding(ui.dp(22), ui.dp(10), ui.dp(22), 0);
        TextView speed = ui.text("", 16, WHITE, true);
        SeekBar slider = new SeekBar(this);
        slider.setMax(38);
        slider.setProgress((int) Math.round(sensitivity * 10) - 2);
        speed.setText(String.format(Locale.US, "Speed %.1f×", sensitivity));
        slider.setOnSeekBarChangeListener(
                new SeekBar.OnSeekBarChangeListener() {
                    @Override
                    public void onProgressChanged(SeekBar b, int n, boolean fromUser) {
                        sensitivity = (n + 2) / 10.0;
                        mapping.sensitivity = sensitivity;
                        speed.setText(String.format(Locale.US, "Speed %.1f×", sensitivity));
                    }

                    @Override
                    public void onStartTrackingTouch(SeekBar b) {}

                    @Override
                    public void onStopTrackingTouch(SeekBar b) {
                        getPreferences(0).edit().putFloat("speed", (float) sensitivity).apply();
                    }
                });
        ui.fill(content, speed, 32, 0);
        ui.fill(content, slider, 50, 0);
        android.widget.Switch motionSwitch = new android.widget.Switch(this);
        motionSwitch.setText("Lift detection · motion sensors");
        motionSwitch.setChecked(motionAssist);
        motionSwitch.setOnCheckedChangeListener(
                (v, b) -> {
                    motionAssist = b;
                    getPreferences(0).edit().putBoolean("assist", b).apply();
                    if (rig != null) {
                        usable = false;
                        rig.motionAssist(b);
                    }
                });
        ui.fill(content, motionSwitch, 48, 0);
        if (rig != null) {
            CheckBox x = new CheckBox(this), y = new CheckBox(this);
            x.setText("Reverse horizontal");
            y.setText("Reverse vertical");
            x.setChecked(mapping.reverseX);
            y.setChecked(mapping.reverseY);
            x.setOnCheckedChangeListener(
                    (v, b) -> {
                        mapping.reverseX = b;
                        getPreferences(0).edit().putBoolean(axisKey() + "x", b).apply();
                    });
            y.setOnCheckedChangeListener(
                    (v, b) -> {
                        mapping.reverseY = b;
                        getPreferences(0).edit().putBoolean(axisKey() + "y", b).apply();
                    });
            ui.fill(content, x, 44, 0);
            ui.fill(content, y, 44, 0);
            ui.fill(
                    content,
                    ui.button(
                            "Restore directions",
                            () -> {
                                restoreDefaults();
                                x.setChecked(false);
                                y.setChecked(false);
                            }),
                    48,
                    5);
        }
        TextView guide =
                ui.text(
                        rig == null
                                ? "Start the camera to learn directions or reset drift."
                                : "Learn axes with two straight 5 cm slides. Reset drift while"
                                        + " stationary.",
                        14,
                        MUTED,
                        false);
        ui.fill(content, guide, -2, 10);
        ScrollView panel = new ScrollView(this);
        panel.addView(content, new ScrollView.LayoutParams(-1, -2));
        AlertDialog.Builder dialog =
                new AlertDialog.Builder(this)
                        .setTitle("Pointer settings")
                        .setView(panel)
                        .setPositiveButton("Done", null);
        if (rig != null) {
            dialog.setNegativeButton(
                    "Reset drift",
                    (d, i) -> {
                        if (rig != null) {
                            usable = false;
                            rig.calibrate();
                        }
                    });
            dialog.setNeutralButton(
                    "Learn axes",
                    (d, i) -> {
                        if (!usable || rig == null) {
                            toast("Wait for tracking first.");
                            return;
                        }
                        if (bridge != null) bridge.send("pause", 0, 0, 0, 0, 0, 0);
                        rx = ry = ax = ay = 0;
                        sweep = 1;
                        ui.title(tune, "Next");
                        ui.title(test, "Cancel");
                        layoutControls();
                    });
        }
        pointerSettings = dialog.create();
        pointerSettings.setOnDismissListener(d -> pointerSettings = null);
        pointerSettings.show();
    }
}
