package com.innoiso.deskglide;

final class Mapping {
    private double xx, xy, yx, yy;
    double sensitivity = 1;
    boolean reverseX, reverseY;

    record Move(double x, double y) {}

    Mapping(boolean front, int minimumMM) {
        double scale = front ? 22 : minimumMM > 80 ? 13 : 6;
        xx = front ? scale : -scale;
        yy = -scale;
    }

    // Inverse basis of two physical 50 mm sweeps. Handles front/rear mirroring and rotation.
    boolean learn(double ax, double ay, double bx, double by) {
        double a = Math.hypot(ax, ay), b = Math.hypot(bx, by), det = ax * by - ay * bx;
        if (!(a >= 6
                && a <= 1000
                && b >= 6
                && b <= 1000
                && a / b >= .45
                && a / b <= 2.2
                && Math.abs(det) > .75 * a * b)) return false;
        xx = 650 * by / det;
        xy = -650 * bx / det;
        yx = 650 * ay / det;
        yy = -650 * ax / det;
        reverseX = reverseY = false;
        return true;
    }

    Move map(double x, double y) {
        double dx = (xx * x + xy * y) * sensitivity * (reverseX ? -1 : 1);
        double dy = (yx * x + yy * y) * sensitivity * (reverseY ? -1 : 1);
        double scale = Math.max(1, Math.hypot(dx, dy) / 96);
        return new Move(dx / scale, dy / scale);
    }
}
