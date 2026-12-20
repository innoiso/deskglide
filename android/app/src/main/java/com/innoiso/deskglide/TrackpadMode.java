package com.innoiso.deskglide;

import static com.innoiso.deskglide.Controls.*;
import static com.innoiso.deskglide.PadView.*;

import android.content.Context;
import android.view.Gravity;
import android.widget.*;

final class TrackpadMode extends LinearLayout {
    final TouchSurface surface;
    private final FrameLayout panel;
    private final Button primary, stop;
    private final Controls ui;

    TrackpadMode(
            Context context,
            Controls ui,
            TouchSurface.Listener listener,
            Runnable action,
            Runnable done) {
        super(context);
        this.ui = ui;
        setOrientation(VERTICAL);
        setBackgroundColor(BG);
        LinearLayout header = ui.row();
        ui.item(header, ui.text("Trackpad", 23, WHITE, true), 1);
        TextView camera = ui.text("●  Camera off", 12, MUTED, true);
        camera.setGravity(Gravity.CENTER);
        camera.setBackground(ui.surface(PANEL, 22));
        header.addView(camera, new LayoutParams(ui.dp(112), ui.dp(32)));
        ui.fill(this, header, 54, 4);
        panel = new FrameLayout(context);
        surface = new TouchSurface(context, listener);
        panel.addView(surface, new FrameLayout.LayoutParams(-1, -1));
        LayoutParams frame = new LayoutParams(-1, 0, 1);
        frame.topMargin = ui.dp(8);
        frame.bottomMargin = ui.dp(12);
        addView(panel, frame);
        tip("1 finger", LIME, "Slide to move · Tap to click · Hold to drag");
        tip("2 fingers", BLUE, "Swipe to scroll · Tap to right-click");
        LinearLayout row = ui.row();
        primary = ui.button("Pair with Mac", action);
        stop = ui.button("Done", done);
        ui.item(row, primary, 1);
        ui.item(row, stop, 1);
        ui.fill(this, row, 54, 14);
    }

    private void tip(String label, int color, String hint) {
        LinearLayout row = ui.row();
        row.addView(ui.text(label, 13, color, true), new LayoutParams(ui.dp(64), -1));
        ui.item(row, ui.text(hint, 13, MUTED, false), 1);
        ui.fill(this, row, 34, 0);
    }

    void show(PadView pad, boolean paired, boolean armed) {
        if (pad.getParent() == null) panel.addView(pad, 0, new FrameLayout.LayoutParams(-1, -1));
        pad.relative(paired);
        pad.mode(armed ? "MAC CONTROL" : paired ? "MAC PREVIEW" : "TRACKPAD PREVIEW");
        ui.title(primary, paired ? "Mouse mode" : "Pair with Mac");
        ui.tint(primary, paired ? PANEL : LIME, paired ? BLUE : BG);
        ui.title(stop, paired ? "Disconnect" : "Done");
        ui.tint(stop, paired ? 0xFF40262D : PANEL, paired ? ALERT : WHITE);
    }

    void hide(PadView pad) {
        surface.cancel();
        panel.removeView(pad);
        pad.relative(false);
    }
}
