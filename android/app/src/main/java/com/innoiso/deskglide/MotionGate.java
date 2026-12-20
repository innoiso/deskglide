package com.innoiso.deskglide;

/** IMU input is a veto, never a displacement. Calibrate to the user's support angle. */
final class MotionGate {
    private double x, y, z;
    private boolean reference, tilted;
    private long lastShock, tiltStart;
    private int reason;

    void reset() {
        reference = tilted = false;
        lastShock = tiltStart = 0;
        reason = 0;
    }

    void gravity(double gx, double gy, double gz, long ms, boolean calibrated) {
        if (!reference || !calibrated) {
            x = gx;
            y = gy;
            z = gz;
            reference = true;
            tilted = false;
            tiltStart = 0;
            return;
        }
        double dx = gx - x, dy = gy - y, dz = gz - z;
        // ~12 degrees away from the learned plane. A stable new plane
        // can be acquired after a deliberate lift and 1 s at rest.
        tilted = dx * dx + dy * dy + dz * dz > 4.2;
        if (!tilted) {
            tiltStart = 0;
            return;
        }
        if (tiltStart == 0) tiltStart = ms;
        if (ms - tiltStart > 1000 && ms - lastShock > 1000) {
            x = gx;
            y = gy;
            z = gz;
            tilted = false;
            tiltStart = 0;
        }
    }

    void acceleration(double normal, long ms) {
        if (Math.abs(normal) > 1.2) {
            lastShock = ms;
            reason = 2;
        }
    }

    void rotation(double x, double y, double z, long ms) {
        if (x * x + y * y + z * z > .72) {
            lastShock = ms;
            reason = 3;
        }
    }

    int reason(long ms) {
        return tilted ? 1 : lastShock != 0 && ms - lastShock < 90 ? reason : 0;
    }
}
