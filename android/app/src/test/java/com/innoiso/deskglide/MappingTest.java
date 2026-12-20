package com.innoiso.deskglide;

import static org.junit.Assert.*;

import org.junit.Test;

public class MappingTest {
    @Test
    public void rearAndFront() {
        assertEquals(12, new Mapping(false, 20).map(-2, 0).x(), 0);
        assertEquals(44, new Mapping(true, 0).map(2, 0).x(), 0);
    }

    @Test
    public void learnsRotatedAxesAndRejectsAmbiguity() {
        Mapping m = new Mapping(false, 20);
        assertTrue(m.learn(0, 65, 65, 0));
        assertEquals(50, m.map(0, 5).x(), .001);
        assertEquals(-30, m.map(3, 0).y(), .001);
        assertFalse(m.learn(0, 0, 0, 0));
        assertFalse(m.learn(14, 0, 14, 0));
        assertFalse(m.learn(15, 0, 0, 1000));
        assertEquals(-30, m.map(3, 0).y(), .001);
    }

    @Test
    public void movementIsBoundedAndReversible() {
        Mapping m = new Mapping(false, 150);
        m.sensitivity = 4;
        m.reverseX = true;
        assertEquals(96, m.map(32, 0).x(), .001);
        m.reverseY = true;
        assertEquals(0, m.map(0, 0).y(), 0);
        assertEquals(96, m.map(0, 1024).y(), .001);
    }

    @Test
    public void rejectsBlankAndIncompleteLiveRuns() {
        Trial r = new Trial();
        r.frames = r.processed = 301;
        r.seconds = 10;
        r.closed = true;
        assertTrue(r.capturePassed());
        assertFalse(r.stillPassed());
        assertFalse(r.fullPass());
        r.validStill = r.stillFrames = 120;
        r.validMotion = 70;
        r.motionPath = 50;
        r.controlError = .1;
        assertTrue(r.fullPass());
        r.stillPath = 7;
        assertFalse(r.fullPass());
        r.stillPath = 0;
        r.closed = false;
        assertFalse(r.fullPass());
    }
}
