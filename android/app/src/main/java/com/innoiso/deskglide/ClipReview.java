package com.innoiso.deskglide;

import android.app.Activity;
import android.app.AlertDialog;
import android.view.Gravity;
import android.view.WindowManager;
import android.widget.*;

final class ClipReview {
    static AlertDialog show(Activity activity, Controls ui, java.io.File clip) {
        LinearLayout layout = ui.column();
        layout.setPadding(ui.dp(18), ui.dp(8), ui.dp(18), ui.dp(6));
        VideoView video = new VideoView(activity);
        int width =
                Math.max(
                        130,
                        Math.min(
                                320,
                                Math.min(
                                        activity.getResources().getConfiguration().screenWidthDp
                                                - 90,
                                        activity.getResources().getConfiguration().screenHeightDp
                                                - 260)));
        FrameLayout screen = new FrameLayout(activity);
        screen.addView(
                video, new FrameLayout.LayoutParams(ui.dp(width), ui.dp(width), Gravity.CENTER));
        ui.fill(layout, screen, Math.max(130, width), 0);
        TextView note =
                ui.text("Tracker crop  ·  No audio  ·  Local recording", 13, PadView.MUTED, false);
        note.setGravity(Gravity.CENTER);
        ui.fill(layout, note, -2, 10);
        SeekBar seek = new SeekBar(activity);
        seek.setMax(10000);
        ui.fill(layout, seek, 42, 4);
        Button play = ui.button("Pause", () -> {});
        ui.fill(layout, play, 46, 4);
        play.setOnClickListener(
                v -> {
                    if (video.isPlaying()) {
                        video.pause();
                        ui.title(play, "Play");
                    } else {
                        video.start();
                        ui.title(play, "Pause");
                    }
                });
        seek.setOnSeekBarChangeListener(
                new SeekBar.OnSeekBarChangeListener() {
                    @Override
                    public void onStartTrackingTouch(SeekBar s) {
                        video.pause();
                    }

                    @Override
                    public void onProgressChanged(SeekBar s, int n, boolean user) {
                        if (user) {
                            video.seekTo(n);
                            ui.title(play, "Play");
                        }
                    }

                    @Override
                    public void onStopTrackingTouch(SeekBar s) {}
                });
        AlertDialog dialog =
                new AlertDialog.Builder(activity)
                        .setTitle("Camera recording")
                        .setView(layout)
                        .setPositiveButton("Done", null)
                        .create();
        dialog.getWindow().addFlags(WindowManager.LayoutParams.FLAG_SECURE);
        dialog.setOnDismissListener(d -> video.stopPlayback());
        dialog.show();
        video.setOnPreparedListener(
                p -> {
                    if (!dialog.isShowing()) return;
                    p.setLooping(true);
                    seek.setMax(p.getDuration());
                    video.start();
                    seek.post(
                            new Runnable() {
                                public void run() {
                                    if (!dialog.isShowing()) return;
                                    if (video.isPlaying())
                                        seek.setProgress(video.getCurrentPosition());
                                    seek.postDelayed(this, 100);
                                }
                            });
                });
        video.setVideoPath(clip.getAbsolutePath());
        return dialog;
    }
}
