package com.innoiso.deskglide;

import static com.innoiso.deskglide.Controls.*;
import static com.innoiso.deskglide.PadView.*;

import android.animation.ValueAnimator;
import android.content.Context;
import android.graphics.*;
import android.os.SystemClock;
import android.view.*;
import android.widget.*;

import java.io.IOException;
import java.io.InputStream;

/** Self-contained first-use illustration. No WebView, camera, or network request. */
final class LiftGuide extends LinearLayout {
    private final Controls ui;
    private final Diagram diagram;
    private final Button play, cancel, done;
    private final LinearLayout body;

    LiftGuide(Context context, Controls ui, Runnable close, Runnable accept) {
        super(context);
        this.ui = ui;
        setOrientation(VERTICAL);
        setBackgroundColor(BG);
        LinearLayout header = ui.row();
        TextView label = ui.text("MOUSE SETUP", 12, LIME, true);
        label.setLetterSpacing(.1f);
        ui.item(header, label, 1);
        diagram = new Diagram(context);
        play = ui.button("Pause", () -> play(!diagram.running));
        ui.tint(play, BG, BLUE);
        header.addView(play, new LayoutParams(ui.dp(77), ui.dp(48)));
        cancel = ui.button("Cancel", close);
        ui.tint(cancel, BG, MUTED);
        header.addView(cancel, new LayoutParams(ui.dp(72), ui.dp(48)));
        ui.fill(this, header, 50, 5);
        ScrollView scroll = new ScrollView(context);
        body = ui.column();
        scroll.addView(body, new ScrollView.LayoutParams(-1, -2));
        addView(scroll, new LayoutParams(-1, 0, 1));
        ui.fill(body, ui.text("Give the camera room", 26, WHITE, true), -2, 6);
        ui.fill(body, diagram, -2, 16);
        step(
                "1",
                "Choose a smooth support",
                "Use anything stable that slides easily, like a small box or a wide lid. Start with"
                    + " 2–3 cm of height.");
        step(
                "2",
                "Keep the lens clear",
                "Place the phone screen up with the camera and flashlight hanging over the edge.");
        step(
                "3",
                "Slide them together",
                "Slide both across a printed page. If the image is blurry, try a taller support. If"
                    + " it’s dark, add light.");
        ui.fill(
                body,
                ui.text("Prefer to leave the phone flat? Try Trackpad.", 13, BLUE, false),
                -2,
                17);
        body.setPadding(0, 0, 0, ui.dp(8));
        done = ui.button("Continue", accept);
        ui.tint(done, LIME, BG);
        ui.fill(this, done, 54, 12);
    }

    void open(boolean continuing) {
        cancel.setVisibility(continuing ? VISIBLE : GONE);
        ui.title(done, continuing ? "Continue" : "Done");
        ((ScrollView) body.getParent()).scrollTo(0, 0);
        play(ValueAnimator.areAnimatorsEnabled());
    }

    private void play(boolean enabled) {
        diagram.start = SystemClock.uptimeMillis();
        diagram.running = enabled;
        diagram.invalidate();
        ui.title(play, enabled ? "Pause" : "Replay");
    }

    private void step(String number, String title, String copy) {
        LinearLayout row = ui.row();
        row.setGravity(Gravity.TOP);
        TextView n = ui.text(number, 14, LIME, true);
        n.setGravity(Gravity.CENTER);
        n.setBackground(ui.surface(0xFF223328, 16));
        row.addView(n, new LayoutParams(ui.dp(28), ui.dp(28)));
        LinearLayout column = ui.column();
        ui.fill(column, ui.text(title, 17, WHITE, true), -2, 2);
        TextView description = ui.text(copy, 15, MUTED, false);
        description.setLineSpacing(ui.dp(2), 1);
        ui.fill(column, description, -2, 5);
        LayoutParams layout = new LayoutParams(0, -2, 1);
        layout.leftMargin = ui.dp(12);
        row.addView(column, layout);
        ui.fill(body, row, -2, 18);
    }

    static final class Diagram extends View {
        private final Paint ink = new Paint(Paint.ANTI_ALIAS_FLAG | Paint.FILTER_BITMAP_FLAG);
        private final RectF rect = new RectF();
        private final Path edges = new Path();
        static final long EXAMPLE_MS = 4500;
        static final long STILL_MS = 1800;
        private Bitmap paper, box, lid, phone, beam, gap;
        boolean running;
        long start;

        Diagram(Context context) {
            super(context);
            ink.setTypeface(Typeface.DEFAULT_BOLD);
            ink.setTextAlign(Paint.Align.CENTER);
            ink.setTextSize(12);
            edges.addRoundRect(0, 0, 360, 220, 22, 22, Path.Direction.CW);
            setImportantForAccessibility(IMPORTANT_FOR_ACCESSIBILITY_NO);
        }

        private Bitmap read(String name) {
            try (InputStream stream = getContext().getAssets().open("glide-" + name + ".png")) {
                return BitmapFactory.decodeStream(stream);
            } catch (IOException e) {
                throw new IllegalStateException("Missing guide layer " + name, e);
            }
        }

        @Override
        protected void onMeasure(int widthSpec, int heightSpec) {
            int w = MeasureSpec.getSize(widthSpec);
            setMeasuredDimension(w, Math.round(w * 220f / 360));
        }

        private float ease(float t, float a, float b) {
            float u = Math.max(0, Math.min(1, (t - a) / (b - a)));
            return u * u * (3 - 2 * u);
        }

        private void image(Canvas c, Bitmap bitmap, float x, float y, float opacity) {
            rect.set(x, y, 360 + x, 220 + y);
            ink.setAlpha(Math.round(opacity * 255));
            c.drawBitmap(bitmap, null, rect, ink);
        }

        @Override
        protected void onDraw(Canvas c) {
            if (paper == null) {
                paper = read("paper");
                phone = read("phone");
                beam = read("beam");
                box = read("box");
                lid = read("lid");
                gap = read("gap");
            }
            // Repeat the same gesture with a second example once the first is offscreen.
            long elapsed = running ? SystemClock.uptimeMillis() - start : STILL_MS;
            boolean showBox = (elapsed / EXAMPLE_MS) % 2 == 0;
            float t = (elapsed % EXAMPLE_MS) / 1000f;
            float y =
                    43
                            - 69 * ease(t, .05f, .58f)
                            + 26 * ease(t, 1.06f, 1.38f)
                            - 26 * ease(t, 3.5f, 3.73f)
                            + 69 * ease(t, 4.03f, 4.43f);
            float support = 245 * (1 - ease(t, .53f, 1.05f) + ease(t, 3.73f, 4.05f));
            float light = ease(t, 1.35f, 1.62f) - ease(t, 3.31f, 3.5f);
            float x =
                    22
                            * (-ease(t, 1.9f, 2.26f)
                                    + 1.4f * ease(t, 2.26f, 2.88f)
                                    - .4f * ease(t, 2.88f, 3.28f));
            c.save();
            c.scale(getWidth() / 360f, getHeight() / 220f);
            c.clipPath(edges);
            image(c, paper, 0, 0, 1);
            image(c, showBox ? box : lid, support + x, 0, 1);
            image(c, beam, x, 0, light);
            image(c, phone, x, y, 1);
            image(c, gap, 0, 0, light);
            c.translate(Math.max(0, x * .22f), 0);
            ink.setColor(BG);
            ink.setAlpha(Math.round(light * 230));
            c.drawRoundRect(290, 89, 346, 108, 9, 9, ink);
            ink.setColor(LIME);
            ink.setAlpha(Math.round(light * 255));
            c.drawText("2–3 cm", 318, 103, ink);
            c.translate(-Math.max(0, x * .22f), 0);
            int step = t < 1.3 || t > 3.5 ? 0 : t < 1.91 ? 1 : 2;
            for (int i = 0; i < 3; i++) {
                ink.setColor(step == i ? LIME : 0x44FFFFFF);
                c.drawRoundRect(139 + i * 29, 17, 162 + i * 29, 20, 2, 2, ink);
            }
            c.restore();
            if (running && isShown()) postInvalidateDelayed(32);
        }
    }
}
