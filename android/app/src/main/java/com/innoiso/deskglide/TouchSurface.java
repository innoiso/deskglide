package com.innoiso.deskglide;

import static com.innoiso.deskglide.PadView.*;

import android.annotation.SuppressLint;
import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.os.SystemClock;
import android.view.HapticFeedbackConstants;
import android.view.MotionEvent;
import android.view.View;

/** Android adapter for the shared, relative touch engine. No sensors or camera. */
final class TouchSurface extends View {
    static {
        System.loadLibrary("glide");
    }

    interface Listener {
        void event(String kind, double dx, double dy);
    }

    private static native int stateSize();

    private static native int update(
            byte[] state, int count, double x, double y, long ms, double[] delta);

    private final byte[] state = new byte[stateSize()];
    private final double[] delta = new double[2];
    private final float[] x = new float[2], y = new float[2];
    private final Paint ring = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final float density;
    private final Listener listener;
    private boolean blocked;
    private int active;
    private final Runnable hold = () -> sample(SystemClock.uptimeMillis());

    TouchSurface(Context context, Listener listener) {
        super(context);
        density = getResources().getDisplayMetrics().density;
        this.listener = listener;
        setContentDescription("Trackpad surface");
        setFocusable(true);
        setClickable(true);
        setOnClickListener(v -> listener.event("left", 0, 0));
    }

    private void sample(long time) {
        if (blocked) return;
        float cx = active == 2 ? (x[0] + x[1]) / 2 : x[0];
        float cy = active == 2 ? (y[0] + y[1]) / 2 : y[0];
        int action = update(state, active, cx / density, cy / density, time, delta);
        String name =
                switch (action) {
                    case 1 -> "frame";
                    case 2 -> "left";
                    case 3 -> "right";
                    case 4 -> "drag";
                    case 5 -> "up";
                    case 6 -> "scroll";
                    default -> null;
                };
        if (name == null) return;
        if (action >= 2 && action <= 4) performHapticFeedback(HapticFeedbackConstants.VIRTUAL_KEY);
        listener.event(name, delta[0], delta[1]);
    }

    void cancel() {
        removeCallbacks(hold);
        blocked = true;
        active = 0;
        if (update(state, -1, 0, 0, SystemClock.uptimeMillis(), delta) == 5)
            listener.event("up", 0, 0);
        invalidate();
    }

    private void collect(MotionEvent e, int skip) {
        active = 0;
        for (int i = 0; i < e.getPointerCount(); i++) {
            if (i == skip) continue;
            if (active < 2) {
                x[active] = e.getX(i);
                y[active] = e.getY(i);
            }
            active++;
        }
    }

    @SuppressLint("ClickableViewAccessibility")
    @Override
    public boolean onTouchEvent(MotionEvent e) {
        int kind = e.getActionMasked();
        if (kind == MotionEvent.ACTION_CANCEL) {
            cancel();
            return true;
        }
        if (kind == MotionEvent.ACTION_DOWN) {
            cancel();
            blocked = false;
            postDelayed(hold, 345);
        }
        if (blocked) return true;
        if (kind != MotionEvent.ACTION_MOVE && kind != MotionEvent.ACTION_DOWN)
            removeCallbacks(hold);
        collect(e, -1);
        sample(e.getEventTime());
        if (kind == MotionEvent.ACTION_UP || kind == MotionEvent.ACTION_POINTER_UP) {
            collect(e, e.getActionIndex());
            sample(e.getEventTime());
        }
        invalidate();
        return true;
    }

    @Override
    protected void onDetachedFromWindow() {
        cancel();
        super.onDetachedFromWindow();
    }

    @Override
    protected void onDraw(Canvas canvas) {
        for (int n = 0; n < Math.min(active, 2); n++) {
            ring.setStyle(Paint.Style.FILL);
            ring.setColor(active == 2 ? BLUE : LIME);
            ring.setAlpha(40);
            canvas.drawCircle(x[n], y[n], 25 * density, ring);
            ring.setStyle(Paint.Style.STROKE);
            ring.setStrokeWidth(1.5f * density);
            ring.setAlpha(255);
            canvas.drawCircle(x[n], y[n], 25 * density, ring);
        }
    }
}
