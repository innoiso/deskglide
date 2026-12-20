package com.innoiso.deskglide;

import java.nio.ByteBuffer;
import java.util.Arrays;

/** Same image estimator as the iOS and macOS builds. One reference frame, no image I/O. */
final class Optics {
    static {
        System.loadLibrary("glide");
    }

    static final int SIDE = 160, SIZE = SIDE * SIDE;
    static final int OK = 0,
            DARK = 1,
            BRIGHT = 2,
            FLAT = 3,
            AMBIGUOUS = 4,
            UNSTABLE = 5,
            LIFT = 6,
            SETTLE = 7,
            CALIBRATE = 8,
            PAUSED = 9;
    static final String[] HINTS = {
        "Tracking",
        "Too dark · raise the phone and add side light",
        "Glare · try matte paper",
        "No detail · raise the lens over printed paper",
        "Pattern unclear · try matte paper or change lighting",
        "Surface lost · check focus and glare in Lens view",
        "Lift detected · set down flat",
        "Finding the surface…",
        "Hold still to calibrate",
        "Paused · reposition the phone"
    };

    static native boolean sample(ByteBuffer plane, int width, int height, int stride, byte[] out);

    static native void match(byte[] previous, byte[] next, double[] result);

    private final double[] noise = new double[18], flow = new double[8];
    private final byte[] reference = new byte[SIZE];
    private boolean hasReference;
    private int good, still;
    private double anchor, last = -1, settleUntil, floor = .28;

    record Reading(
            int issue,
            double x,
            double y,
            double confidence,
            double light,
            double detail,
            double floor,
            int calibration,
            int rawIssue) {
        boolean valid() {
            return issue == OK;
        }

        double length() {
            return Math.hypot(x, y);
        }
    }

    void reposition(double time) {
        hasReference = false;
        settleUntil = time + .18;
        good = 0;
        if (still < noise.length) still = 0;
    }

    void reset() {
        still = good = 0;
        hasReference = false;
        settleUntil = last = -1;
        floor = .28;
    }

    private void remember(byte[] data, double time) {
        System.arraycopy(data, 0, reference, 0, SIZE);
        hasReference = true;
        anchor = time;
    }

    Reading process(byte[] data, double time, boolean lifting, boolean paused, int degrees) {
        if (last >= 0 && (time < last || time - last > .20)) reposition(time);
        last = time;
        match(hasReference ? reference : data, data, flow);
        int issue = (int) flow[0];
        double x = 0, y = 0;
        double length = Math.hypot(flow[1], flow[2]);
        if (paused || lifting) {
            reposition(time);
            issue = paused ? PAUSED : LIFT;
        } else if (issue != OK) {
            remember(data, time);
            good = 0;
            if (still < noise.length) still = 0;
        } else if (++good < 3 || !hasReference || time < settleUntil) {
            remember(data, time);
            issue = SETTLE;
        } else if (still < noise.length) {
            remember(data, time);
            if (length > .55) still = 0;
            else noise[still++] = length;
            if (still == noise.length) {
                Arrays.sort(noise);
                floor = Math.min(.75, Math.max(.28, noise[16] * 2.5));
            }
            issue = CALIBRATE;
        } else if (length >= floor) {
            remember(data, time);
            switch (degrees) {
                case 90 -> {
                    x = -flow[2];
                    y = flow[1];
                }
                case 180 -> {
                    x = -flow[1];
                    y = -flow[2];
                }
                case 270 -> {
                    x = flow[2];
                    y = -flow[1];
                }
                default -> {
                    x = flow[1];
                    y = flow[2];
                }
            }
        } else if (time - anchor > .25) remember(data, time);
        return new Reading(
                issue,
                x,
                y,
                flow[3],
                flow[4],
                flow[5],
                floor,
                still * 100 / noise.length,
                (int) flow[0]);
    }

    void release() {
        reset();
        Arrays.fill(reference, (byte) 0);
    }

    // Control measurement only. This known translation is never sent to a cursor.
    static double shiftedControl(byte[] source) {
        byte[] shifted = new byte[SIZE];
        for (int y = 0; y < SIDE; y++) {
            for (int x = 0; x < SIDE; x++) {
                shifted[y * SIDE + x] =
                        source[Math.min(SIDE - 1, y + 5) * SIDE + Math.max(0, x - 7)];
            }
        }
        double[] result = new double[8];
        match(source, shifted, result);
        Arrays.fill(shifted, (byte) 0);
        return result[0] == OK ? Math.hypot(result[1] - 7, result[2] + 5) : Double.NaN;
    }
}
