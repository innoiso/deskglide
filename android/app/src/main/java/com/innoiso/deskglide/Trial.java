package com.innoiso.deskglide;

import java.util.Locale;

final class Trial {
    final String id = "test-" + java.util.UUID.randomUUID();
    String camera = "Camera unavailable", error;
    int encoded, frames, processed, stillFrames, validStill, motionFrames, validMotion;
    double seconds,
            stillPath,
            stillX,
            stillY,
            motionPath,
            motionX,
            motionY,
            meanLight,
            meanDetail,
            ms;
    double controlError = Double.NaN;
    final int[] issues = new int[10], motionReasons = new int[4];
    boolean closed, torchApplied, torchFired, torchOffObserved;

    void add(Optics.Reading r, double elapsed, double workMS, byte[] frame, boolean test) {
        frames++;
        seconds = elapsed;
        issues[r.issue()]++;
        ms += (workMS - ms) / frames;
        meanLight += (r.light() - meanLight) / frames;
        meanDetail += (r.detail() - meanDetail) / frames;
        processed++;
        if (!test) return;
        if (elapsed >= 2 && elapsed < 6) {
            stillFrames++;
            if (r.valid()) {
                validStill++;
                stillPath += r.length();
                stillX += r.x();
                stillY += r.y();
            }
        } else if (elapsed >= 6 && elapsed < 10) {
            motionFrames++;
            if (r.valid()) {
                validMotion++;
                motionPath += r.length();
                motionX += r.x();
                motionY += r.y();
            }
        }
        if (elapsed >= 1.5 && Double.isNaN(controlError) && r.rawIssue() == Optics.OK) {
            controlError = Optics.shiftedControl(frame);
        }
    }

    double fps() {
        return seconds > 0 ? (frames - 1) / seconds : 0;
    }

    boolean capturePassed() {
        return closed
                && frames >= 90
                && frames == processed
                && seconds >= 9.9
                && fps() >= 10
                && error == null;
    }

    boolean stillPassed() {
        return stillFrames >= 25 && validStill >= stillFrames * .75 && stillPath <= 3;
    }

    boolean movementObserved() {
        return validMotion >= 8 && motionPath >= 4;
    }

    boolean controlPassed() {
        return controlError <= .6;
    }

    boolean fullPass() {
        return capturePassed() && stillPassed() && movementObserved() && controlPassed();
    }

    static String prompt(double seconds) {
        if (seconds < 2) return "Set down flat · get ready";
        if (seconds < 6) return "Hold still";
        if (seconds < 10) return "Slide right, then away";
        return "Releasing camera…";
    }

    String evidence() {
        return summary()
                + "\n"
                + "Issues (track, dark, glare, flat, ambiguous, unstable, lift, settling,"
                + " calibration, pause) "
                + java.util.Arrays.toString(issues)
                + "\nMotion (clear, tilt, acceleration, rotation) "
                + java.util.Arrays.toString(motionReasons)
                + "\nTorch applied="
                + torchApplied
                + " fired="
                + torchFired
                + " observedOff="
                + torchOffObserved
                + " processed="
                + processed
                + " encoded="
                + encoded;
    }

    String summary() {
        return String.format(
                        Locale.US,
                        "%s\n"
                            + "%d frames  ·  %.1f fps  ·  %.2f ms/frame\n"
                            + "Light %.0f/255  ·  detail %.1f\n\n"
                            + "%s  Still   %d/%d usable\n"
                            + "%.2f px path   %.2f px net\n\n"
                            + "%s  Motion   %d/%d usable\n"
                            + "%.2f px path   %.2f px net\n\n"
                            + "%s  Synthetic shift on live frame\n"
                            + "%s\n\n"
                            + "%s",
                        camera,
                        frames,
                        fps(),
                        ms,
                        meanLight,
                        meanDetail,
                        stillPassed() ? "PASS" : "CHECK",
                        validStill,
                        stillFrames,
                        stillPath,
                        Math.hypot(stillX, stillY),
                        movementObserved() ? "SEEN" : "UNVERIFIED",
                        validMotion,
                        motionFrames,
                        motionPath,
                        Math.hypot(motionX, motionY),
                        controlPassed() ? "PASS" : "CHECK",
                        Double.isNaN(controlError)
                                ? "No textured frame"
                                : String.format(
                                        Locale.US, "(+7, −5) · %.3f px error", controlError),
                        closed ? "Camera released" : "Camera release unconfirmed")
                + (error == null ? "" : "\n" + error)
                + (encoded > 0 ? "\nSaved on device · " + encoded + " video frames" : "");
    }
}
