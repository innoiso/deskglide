package com.innoiso.deskglide;

import static org.junit.Assert.*;

import org.junit.Test;

public class MotionGateTest {
    @Test
    public void allowsSteadyAngledStartAndDetectsChanges() {
        MotionGate m = new MotionGate();
        m.gravity(0, 8, 5, 1, false);
        m.gravity(0, 8, 5, 1100, true);
        assertEquals(0, m.reason(1100));
        m.gravity(0, 0, 9.8, 1200, true);
        assertEquals(1, m.reason(1210));
        m.gravity(0, 0, 9.8, 2400, true);
        assertEquals(0, m.reason(2410));
    }

    @Test
    public void shocksClearAndReset() {
        MotionGate m = new MotionGate();
        m.acceleration(-1.5, 1800);
        assertEquals(2, m.reason(1840));
        assertEquals(0, m.reason(1920));
        m.rotation(0, .9, 0, 2000);
        assertEquals(3, m.reason(2050));
        m.reset();
        assertEquals(0, m.reason(2050));
    }
}
