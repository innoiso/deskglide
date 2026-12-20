package com.innoiso.deskglide;

import android.content.Context;
import android.graphics.*;
import android.os.SystemClock;
import android.view.View;

import java.util.Locale;

final class PadView extends View {
    static final int LIME = 0xFFBEF777, WHITE = 0xFFF1F5FB, MUTED = 0xFFA5B4C5, BLUE = 0xFF9CB8FF;
    private final Paint p = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Path arrow = new Path();
    private final float d;
    private Bitmap monitor;
    private final int[] gray = new int[160 * 160];
    private int rotation;
    private boolean scanning, relative;

    void relative(boolean value) {
        relative = value;
        invalidate();
    }

    private final RectF imageBounds = new RectF();
    private final RectF panel = new RectF();
    private final Typeface medium = Typeface.create("sans-serif-medium", Typeface.NORMAL);
    private final float[] trailX = new float[12], trailY = new float[12];
    private int trail;
    private long moved;

    void scanning(boolean value) {
        scanning = value;
        mode(value ? "PAIR WITH MAC" : "CURSOR PREVIEW");
    }

    boolean hasImage() {
        return monitor != null;
    }

    void monitor(byte[] plane, int degrees) {
        if (monitor == null) monitor = Bitmap.createBitmap(160, 160, Bitmap.Config.ARGB_8888);
        for (int i = 0; i < gray.length; i++) gray[i] = 0xff000000 | ((plane[i] & 255) * 0x010101);
        monitor.setPixels(gray, 0, 160, 0, 0, 160, 160);
        rotation = degrees;
        invalidate();
    }

    void clearMonitor() {
        if (monitor != null) monitor.eraseColor(Color.BLACK);
        monitor = null;
        java.util.Arrays.fill(gray, 0);
        invalidate();
    }

    private float x = .5f, y = .5f, markerX = .24f, markerY = .37f;
    private int scroll, hits;
    private boolean dragging;
    private long flash;
    private String event = "Aim for the ring", title = "ON-SCREEN PREVIEW";

    PadView(Context context) {
        super(context);
        d = getResources().getDisplayMetrics().density;
        setContentDescription("On-screen cursor preview");
        arrow.moveTo(0, 0);
        arrow.lineTo(8 * d, 26 * d);
        arrow.lineTo(13 * d, 17 * d);
        arrow.lineTo(24 * d, 14 * d);
        arrow.close();
    }

    void move(double dx, double dy) {
        if (getWidth() == 0 || getHeight() == 0) return;
        if (SystemClock.uptimeMillis() - moved > 400) trail = 0;
        for (int n = Math.min(11, trail); n > 0; n--) {
            trailX[n] = trailX[n - 1];
            trailY[n] = trailY[n - 1];
        }
        trailX[0] = x;
        trailY[0] = y;
        trail = Math.min(12, trail + 1);
        moved = SystemClock.uptimeMillis();
        x = Math.max(.028f, Math.min(.95f, x + (float) (dx * d / Math.max(getWidth(), 1) * .30)));
        y = Math.max(.14f, Math.min(.80f, y + (float) (dy * d / Math.max(getHeight(), 1) * .30)));
        if (dragging) {
            markerX = x;
            markerY = y;
        }
        invalidate();
    }

    void mode(String value) {
        title = value;
        invalidate();
    }

    void center() {
        x = y = .5f;
        trail = 0;
        event = relative ? "Try a gesture" : "Aim for the ring";
        invalidate();
    }

    void action(String kind, int delta) {
        switch (kind) {
            case "left" -> {
                boolean hit =
                        !relative
                                && Math.hypot(
                                                (x - markerX) * getWidth(),
                                                (y - markerY) * getHeight())
                                        < 25 * d;
                event = hit ? "Hit " + (++hits) : "Left click";
                if (hit) {
                    markerX = markerX < .5 ? .74f : .24f;
                    markerY = hits % 3 == 1 ? .64f : hits % 3 == 2 ? .53f : .37f;
                }
            }
            case "right" -> event = "Right click";
            case "drag" -> {
                dragging = true;
                markerX = x;
                markerY = y;
                event = "Dragging";
            }
            case "up" -> {
                if (dragging) event = "Dropped";
                dragging = false;
            }
            case "scroll" -> {
                scroll += delta;
                event = "Scroll " + (delta > 0 ? "↑ " : "↓ ") + Math.abs(scroll);
            }
            case "pause" -> {
                event = "Repositioning";
                dragging = false;
            }
        }
        if (kind.equals("right") || kind.equals("left")) flash = SystemClock.uptimeMillis();
        invalidate();
    }

    boolean dragging() {
        return dragging;
    }

    float cursorX() {
        return x;
    }

    float cursorY() {
        return y;
    }

    String event() {
        return event;
    }

    private void label(
            Canvas c, String text, float x, float y, float size, int color, boolean right) {
        p.setStyle(Paint.Style.FILL);
        p.setTextSize(size * d);
        p.setTypeface(medium);
        p.setTextAlign(right ? Paint.Align.RIGHT : Paint.Align.LEFT);
        p.setColor(color);
        c.drawText(text, x, y, p);
    }

    @Override
    protected void onDraw(Canvas c) {
        super.onDraw(c);
        float w = getWidth(), h = getHeight(), px = w * x, py = h * y;
        p.setStyle(Paint.Style.FILL);
        p.setColor(0xFF121D27);
        c.drawRoundRect(0, 0, w, h, 23 * d, 23 * d, p);
        panel.set(d * .5f, d * .5f, w - d * .5f, h - d * .5f);
        p.setStrokeWidth(d);
        p.setStyle(Paint.Style.STROKE);
        p.setColor(0xFF263747);
        c.drawRoundRect(panel, 23 * d, 23 * d, p);
        p.setStyle(Paint.Style.FILL);
        p.setColor(0xFF304151);
        for (float i = 20 * d; i < w - 12 * d; i += 18 * d)
            for (float j = 42 * d; j < h - 30 * d; j += 18 * d) c.drawCircle(i, j, .95f * d, p);
        if (relative) {
            label(
                    c,
                    title,
                    17 * d,
                    26 * d,
                    12,
                    title.equals("MAC CONTROL") ? Controls.ALERT : LIME,
                    false);
            label(c, event, 17 * d, h - 17 * d, 14, WHITE, false);
            return;
        }
        if (monitor != null) {
            float half = Math.min(w * .46f, (h - 70 * d) * .5f);
            c.save();
            c.rotate(rotation, w / 2, h / 2);
            p.setColor(Color.WHITE);
            imageBounds.set(w / 2 - half, h / 2 - half, w / 2 + half, h / 2 + half);
            c.drawBitmap(monitor, null, imageBounds, p);
            c.restore();
        }
        if (scanning) {
            float half = Math.min(w * .46f, (h - 70 * d) * .5f);
            c.save();
            c.translate(w / 2, h / 2);
            p.setStrokeWidth(3 * d);
            p.setColor(LIME);
            p.setStrokeCap(Paint.Cap.ROUND);
            for (int i = 0; i < 4; i++) {
                c.drawLine(-half, -half, -half + 22 * d, -half, p);
                c.drawLine(-half, -half, -half, -half + 22 * d, p);
                c.rotate(90);
            }
            c.restore();
            p.setStrokeCap(Paint.Cap.BUTT);
            label(c, title, 17 * d, 25 * d, 11, MUTED, false);
            label(c, "One-time QR code", 17 * d, h - 14 * d, 13, WHITE, false);
            return;
        }
        p.setColor(0xFF6887B9);
        for (int i = 0; i < 5; i++) {
            float top = h / 2 + ((i - 2) * 13 + Math.floorMod(scroll, 13) - 6) * d;
            c.drawRoundRect(w - 14 * d, top, w - 8 * d, top + 2 * d, d, d, p);
        }
        if (monitor == null) {
            p.setStyle(Paint.Style.STROKE);
            p.setStrokeWidth(d * 1.4f);
            p.setColor(BLUE);
            c.drawCircle(markerX * w, markerY * h, 21 * d, p);
            p.setStyle(Paint.Style.FILL);
            p.setColor(0x349CB8FF);
            c.drawCircle(markerX * w, markerY * h, 17 * d, p);
            p.setColor(BLUE);
            c.drawCircle(markerX * w, markerY * h, 3 * d, p);
            long age = SystemClock.uptimeMillis() - flash;
            if (age < 350) {
                p.setStyle(Paint.Style.STROKE);
                p.setColor(LIME);
                p.setAlpha((int) (255 * (1 - age / 350f)));
                c.drawCircle(px, py, (10 + age / 12f) * d, p);
                postInvalidateOnAnimation();
            }
            float decay = Math.max(0, 1 - (SystemClock.uptimeMillis() - moved) / 360f);
            if (decay > 0 && trail > 0) {
                p.setStyle(Paint.Style.FILL);
                p.setColor(LIME);
                for (int n = 0; n < trail; n++) {
                    p.setAlpha((int) (decay * (1 - n / 12f) * 95));
                    c.drawCircle(trailX[n] * w, trailY[n] * h, (4f - n * .24f) * d, p);
                }
                postInvalidateOnAnimation();
            }
            p.setStyle(Paint.Style.FILL);
            p.setColor(0x183F69FF);
            c.drawCircle(markerX * w, markerY * h, 30 * d, p);
            c.save();
            c.translate(px, py);
            p.setStyle(Paint.Style.STROKE);
            p.setColor(0xFF07101A);
            p.setStrokeWidth(4 * d);
            p.setStrokeJoin(Paint.Join.ROUND);
            c.drawPath(arrow, p);
            p.setStyle(Paint.Style.FILL);
            p.setColor(dragging ? WHITE : LIME);
            c.drawPath(arrow, p);
            c.restore();
        }
        label(c, title, 17 * d, 25 * d, 11, MUTED, false);
        label(c, event, 17 * d, h - 16 * d, 14, dragging ? LIME : WHITE, false);
        label(
                c,
                String.format(
                        Locale.US, "%03d  /  %03d", Math.round(1000 * x), Math.round(1000 * y)),
                w - 17 * d,
                h - 16 * d,
                12,
                MUTED,
                true);
    }
}
