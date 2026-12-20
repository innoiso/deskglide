package com.innoiso.deskglide;

import static com.innoiso.deskglide.Controls.*;
import static com.innoiso.deskglide.PadView.*;

import android.annotation.SuppressLint;
import android.content.Context;
import android.content.SharedPreferences;
import android.graphics.Typeface;
import android.os.SystemClock;
import android.text.SpannableString;
import android.text.Spanned;
import android.text.style.ForegroundColorSpan;
import android.text.style.RelativeSizeSpan;
import android.view.*;
import android.widget.*;

/** The buttons and toolbar form one adjustable group. Blank space takes no input. */
final class MouseMode extends LinearLayout {
    interface Delegate {
        boolean canPress();

        void action(String kind, int amount);

        void lift(boolean held);

        void exit();

        void stop();

        void light();

        void trackpad();
    }

    private final Controls ui;
    private final Delegate controller;
    private final Button left, right, light;
    private final TextView status, response, heightLabel, positionLabel;
    private final LinearLayout keys, editor, controls;
    private final View spacer;
    private final SeekBar height, position;
    private final SharedPreferences layout;
    private boolean editing;
    private int travel, dragFrom;
    private float editStart;
    private boolean leftDown, rightDown, dragging, scrolling, chord, blocked;
    private float downY, lastY;
    private long started;
    private final Runnable startDrag = this::beginDrag;

    @SuppressLint("ClickableViewAccessibility")
    MouseMode(Context context, Controls ui, Delegate controller) {
        super(context);
        this.ui = ui;
        this.controller = controller;
        setOrientation(VERTICAL);
        setPadding(ui.dp(12), ui.dp(6), ui.dp(12), ui.dp(12));
        setBackgroundColor(BG);
        setMotionEventSplittingEnabled(true);
        layout = context.getSharedPreferences("mouseLayout", Context.MODE_PRIVATE);
        spacer = new View(context);
        ui.fill(this, spacer, 0, 0);
        keys = ui.row();
        keys.setMotionEventSplittingEnabled(true);
        left = key("Left", "Left button", true);
        right = key("Right", "Right button", false);
        ui.item(keys, left, 1);
        ui.item(keys, right, 1);
        ui.fill(this, keys, 148, 0);
        controls = ui.column();
        LinearLayout strip = ui.row();
        Button exit = ui.button("Exit mode", controller::exit);
        light = ui.button("Flashlight", controller::light);
        ui.item(strip, exit, 1);
        ui.item(strip, light, 1);
        ui.item(strip, ui.button("Trackpad", controller::trackpad), 1);
        ui.item(strip, stopButton(), .76f);
        ui.fill(controls, strip, 50, 10);

        LinearLayout feedback = ui.row();
        LinearLayout info = ui.column();
        status = ui.text("●  Camera on", 13, LIME, true);
        status.setSingleLine();
        status.setAutoSizeTextTypeUniformWithConfiguration(
                10, 13, 1, android.util.TypedValue.COMPLEX_UNIT_SP);
        ui.fill(info, status, 24, 3);
        response = ui.text("", 13, MUTED, false);
        response.setMaxLines(3);
        ui.fill(info, response, -2, 2);
        ui.item(feedback, info, 1);
        Button adjust = ui.button("↕  Adjust", () -> edit(true));
        adjust.setContentDescription("Adjust");
        feedback.addView(adjust, new LayoutParams(ui.dp(94), ui.dp(48)));
        ui.fill(controls, feedback, 80, 5);
        ui.fill(this, controls, -2, 0);

        editor = ui.column();
        positionLabel = ui.text("", 13, BLUE, true);
        heightLabel = ui.text("", 13, BLUE, true);
        position = slider("Position", positionLabel, 100, layout.getInt("position", 0));
        height = slider("Height", heightLabel, 292, layout.getInt("height", 60));
        LinearLayout actions = ui.row();
        Button reset =
                ui.button(
                        "Reset",
                        () -> {
                            position.setProgress(0);
                            height.setProgress(60);
                        });
        Button done = ui.button("Done", () -> edit(false));
        ui.tint(done, LIME, BG);
        ui.item(actions, reset, 1);
        ui.item(actions, done, 1);
        ui.item(actions, stopButton(), 1);
        ui.fill(editor, actions, 46, 3);
        TextView guidance =
                ui.text(
                        "Tracking paused  ·  Drag the buttons or use the sliders",
                        12,
                        MUTED,
                        false);
        guidance.setGravity(Gravity.CENTER);
        ui.fill(editor, guidance, 22, 2);
        ui.fill(this, editor, -2, 0);
        editor.setVisibility(GONE);
        setOnTouchListener((view, event) -> true);
    }

    private Button stopButton() {
        Button stop = ui.button("Stop", controller::stop);
        ui.tint(stop, 0xFF40262D, ALERT);
        return stop;
    }

    private SeekBar slider(String label, TextView value, int maximum, int initial) {
        LinearLayout row = ui.row();
        row.addView(ui.text(label, 13, WHITE, true), new LayoutParams(ui.dp(68), -1));
        SeekBar slider = new SeekBar(getContext());
        slider.setMax(maximum);
        slider.setProgress(initial);
        slider.setContentDescription("Button " + label.toLowerCase(java.util.Locale.US));
        slider.setProgressTintList(android.content.res.ColorStateList.valueOf(LIME));
        slider.setThumbTintList(android.content.res.ColorStateList.valueOf(LIME));
        ui.item(row, slider, 1);
        value.setGravity(Gravity.END | Gravity.CENTER_VERTICAL);
        row.addView(value, new LayoutParams(ui.dp(54), -1));
        ui.fill(editor, row, 46, 1);
        slider.setOnSeekBarChangeListener(
                new SeekBar.OnSeekBarChangeListener() {
                    public void onStartTrackingTouch(SeekBar bar) {}

                    public void onStopTrackingTouch(SeekBar bar) {}

                    public void onProgressChanged(SeekBar bar, int progress, boolean user) {
                        requestLayout();
                    }
                });
        return slider;
    }

    @Override
    protected void onMeasure(int widthSpec, int heightSpec) {
        int room =
                Math.max(
                        0,
                        MeasureSpec.getSize(heightSpec)
                                - getPaddingTop()
                                - getPaddingBottom()
                                - ui.dp(174));
        int keyHeight = Math.min(room, ui.dp(88 + height.getProgress()));
        travel = room - keyHeight;
        spacer.getLayoutParams().height = Math.round(travel * (position.getProgress() / 100f));
        keys.getLayoutParams().height = keyHeight;
        positionLabel.setText(position.getProgress() + "%");
        heightLabel.setText(
                Math.round(keyHeight / getResources().getDisplayMetrics().density) + " dp");
        position.setEnabled(travel > 0);
        super.onMeasure(widthSpec, heightSpec);
    }

    boolean editing() {
        return editing;
    }

    void edit(boolean begin) {
        if (editing == begin) return;
        cancel();
        editing = begin;
        controller.lift(editing);
        controls.setVisibility(begin ? GONE : VISIBLE);
        editor.setVisibility(begin ? VISIBLE : GONE);
        keys.setImportantForAccessibility(
                begin
                        ? IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS
                        : IMPORTANT_FOR_ACCESSIBILITY_AUTO);
        if (!begin)
            layout.edit()
                    .putInt("height", height.getProgress())
                    .putInt("position", position.getProgress())
                    .apply();
    }

    private void moveGroup(MotionEvent e) {
        if (e.getActionMasked() == MotionEvent.ACTION_DOWN) {
            editStart = e.getRawY();
            dragFrom = position.getProgress();
        } else if (e.getActionMasked() == MotionEvent.ACTION_MOVE && travel > 0) {
            position.setProgress(dragFrom + Math.round(100 * (e.getRawY() - editStart) / travel));
        }
    }

    void display(String label, String hint, boolean armed) {
        status.setText(label);
        status.setTextColor(armed ? ALERT : LIME);
        response.setText(chord ? "Repositioning · release both to resume" : hint);
    }

    void flashlight(boolean on, boolean enabled) {
        ui.title(light, on ? "Light on" : "Flashlight");
        ui.tint(light, on ? 0xFFFFDB80 : PANEL, on ? BG : WHITE);
        light.setContentDescription(on ? "Turn flashlight off" : "Turn flashlight on");
        light.setEnabled(enabled);
        light.setAlpha(enabled ? 1 : .4f);
    }

    @SuppressLint("ClickableViewAccessibility")
    private Button key(String title, String description, boolean isLeft) {
        Button b =
                ui.button(
                        title,
                        () -> {
                            if (!editing && controller.canPress())
                                controller.action(isLeft ? "left" : "right", 0);
                        });
        b.setAutoSizeTextTypeWithDefaults(TextView.AUTO_SIZE_TEXT_TYPE_NONE);
        b.setTextSize(25);
        b.setMaxLines(2);
        b.setGravity(Gravity.CENTER);
        b.setLineSpacing(ui.dp(5), 1f);
        restore(b, isLeft);
        b.setContentDescription(description);
        b.setTypeface(Typeface.create("sans-serif-medium", Typeface.NORMAL));
        b.setOnTouchListener(
                (v, e) -> {
                    if (editing) {
                        moveGroup(e);
                        return true;
                    }
                    switch (e.getActionMasked()) {
                        case MotionEvent.ACTION_DOWN -> down(isLeft, e.getY());
                        case MotionEvent.ACTION_MOVE -> {
                            if (!isLeft) scroll(e.getY());
                        }
                        case MotionEvent.ACTION_UP -> up(isLeft, false);
                        case MotionEvent.ACTION_CANCEL -> up(isLeft, true);
                    }
                    return true;
                });
        return b;
    }

    private void restore(Button key, boolean primary) {
        String label = primary ? "Left" : "Right";
        String tip = primary ? "Hold to drag" : "Swipe to scroll";
        SpannableString text = new SpannableString(label + "\n" + tip);
        text.setSpan(
                new RelativeSizeSpan(.53f),
                label.length() + 1,
                text.length(),
                Spanned.SPAN_EXCLUSIVE_EXCLUSIVE);
        text.setSpan(
                new ForegroundColorSpan(primary ? LIME : BLUE),
                label.length() + 1,
                text.length(),
                Spanned.SPAN_EXCLUSIVE_EXCLUSIVE);
        key.setText(text);
        ui.tint(key, primary ? 0xFF192B2D : 0xFF192738, WHITE);
    }

    private void down(boolean isLeft, float y) {
        if (!controller.canPress()) blocked = true;
        (isLeft ? left : right).performHapticFeedback(HapticFeedbackConstants.VIRTUAL_KEY);
        if (isLeft) {
            leftDown = true;
            started = SystemClock.uptimeMillis();
            ui.tint(left, LIME, BG);
            left.setText("Left");
        } else {
            rightDown = true;
            lastY = downY = y;
            ui.tint(right, BLUE, BG);
            right.setText("Right");
        }
        if (leftDown && rightDown) {
            left.removeCallbacks(startDrag);
            if (dragging) controller.action("up", 0);
            dragging = false;
            chord = true;
            left.setText("Lift");
            right.setText("Lift");
            controller.lift(true);
        } else if (isLeft) left.postDelayed(startDrag, 220);
    }

    private void beginDrag() {
        if (!leftDown || dragging || blocked || chord) return;
        dragging = true;
        left.setText("Drag");
        left.performHapticFeedback(HapticFeedbackConstants.LONG_PRESS);
        controller.action("drag", 0);
    }

    void moving() {
        if (leftDown && SystemClock.uptimeMillis() - started > 65) beginDrag();
    }

    private void scroll(float y) {
        if (chord || blocked || !rightDown) return;
        if (!scrolling && Math.abs(y - downY) < ui.dp(6)) return;
        scrolling = true;
        right.setText("Scroll");
        int distance = Math.round((lastY - y) / ui.dp(1));
        if (distance != 0) {
            controller.action("scroll", Math.max(-80, Math.min(80, distance)));
            lastY = y;
        }
    }

    private void up(boolean isLeft, boolean cancelled) {
        if (isLeft ? !leftDown : !rightDown) return;
        if (isLeft) {
            leftDown = false;
            left.removeCallbacks(startDrag);
            if (dragging) controller.action("up", 0);
            else if (!chord && !cancelled && !blocked) controller.action("left", 0);
            dragging = false;
            restore(left, true);
        } else {
            rightDown = false;
            if (!chord && !scrolling && !cancelled && !blocked) controller.action("right", 0);
            scrolling = false;
            restore(right, false);
        }
        if (!leftDown && !rightDown) {
            if (chord) controller.lift(false);
            chord = blocked = false;
        }
    }

    void cancel() {
        left.removeCallbacks(startDrag);
        up(true, true);
        up(false, true);
    }

    void trackingLost() {
        if (chord || (!leftDown && !rightDown)) return;
        blocked = true;
        left.removeCallbacks(startDrag);
        if (dragging) {
            controller.action("up", 0);
            dragging = false;
            left.setText("Lifted");
        }
    }
}
