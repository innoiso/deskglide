package com.innoiso.deskglide;

import static org.junit.Assert.*;

import android.app.Instrumentation;
import android.content.Context;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.os.SystemClock;

import androidx.test.ext.junit.runners.AndroidJUnit4;
import androidx.test.platform.app.InstrumentationRegistry;

import org.junit.*;
import org.junit.runner.RunWith;

import java.io.File;
import java.util.Random;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicBoolean;

@RunWith(AndroidJUnit4.class)
public class WifiTests {
    private final Instrumentation runner = InstrumentationRegistry.getInstrumentation();
    private final Context context = runner.getTargetContext();

    private byte[] qr;
    private int side;

    private void readOffer(int cycle) {
        File file = new File(context.getCacheDir(), "offer-" + cycle + ".png");
        long expires = SystemClock.elapsedRealtime() + 20000;
        while (SystemClock.elapsedRealtime() < expires && !file.exists()) SystemClock.sleep(70);
        assertTrue("Waiting for the Mac QR", file.isFile());
        Bitmap image = BitmapFactory.decodeFile(file.getAbsolutePath());
        assertTrue(file.delete());
        assertNotNull("Invalid QR fixture", image);
        side = image.getWidth();
        int[] rgb = new int[side * side];
        image.getPixels(rgb, 0, side, 0, 0, side, side);
        image.recycle();
        qr = new byte[rgb.length];
        for (int i = 0; i < qr.length; i++) qr[i] = (byte) (rgb[i] & 255);
    }

    private PairingCode scan() {
        PairingCode offer = new PairScanner().decode(qr, side);
        assertNotNull("Android scanner could not decode the Mac QR", offer);
        return offer;
    }

    @Test
    public void emulatorMacPreview() throws Exception {
        Assume.assumeTrue(
                "Explicit emulator Wi-Fi test",
                "yes".equals(InstrumentationRegistry.getArguments().getString("wifi")));
        for (int cycle = 1; cycle <= 2; cycle++) {
            readOffer(cycle);
            if (cycle == 1) {
                PairingCode invalid = scan();
                new java.security.SecureRandom().nextBytes(invalid.key);
                CountDownLatch denied = new CountDownLatch(1);
                AtomicBoolean accepted = new AtomicBoolean();
                MacBridge wrong =
                        new MacBridge(
                                context,
                                (text, armed, ended) -> {
                                    if (ended) denied.countDown();
                                    else accepted.set(true);
                                });
                wrong.start(invalid);
                assertTrue(denied.await(12, TimeUnit.SECONDS));
                assertFalse("Wrong session accepted", accepted.get());
            }
            CountDownLatch connected = new CountDownLatch(1), closed = new CountDownLatch(1);
            AtomicBoolean armed = new AtomicBoolean();
            MacBridge link =
                    new MacBridge(
                            context,
                            (text, control, ended) -> {
                                if (ended) closed.countDown();
                                else {
                                    armed.set(control);
                                    connected.countDown();
                                }
                            });
            try {
                link.start(scan());
                assertTrue("TLS pairing timed out", connected.await(11, TimeUnit.SECONDS));
                assertFalse(armed.get());
                // The synthetic frame pair goes through the production JNI estimator and mapping.
                byte[] still = new byte[Optics.SIZE], shifted = still.clone();
                new Random(143).nextBytes(still);
                for (int y = 0; y < 160; y++)
                    for (int x = 0; x < 160; x++)
                        shifted[160 * y + x] =
                                still[160 * Math.max(0, y - 3) + Math.min(159, x + 6)];
                Optics optics = new Optics();
                for (int n = 0; n < 27; n++) optics.process(still, n / 30.0, false, false, 0);
                Optics.Reading flow = optics.process(shifted, 27.0 / 30, false, false, 0);
                assertTrue(flow.valid());
                Mapping.Move move = new Mapping(false, 20).map(flow.x(), flow.y());
                assertEquals(36, move.x(), 1);
                assertEquals(-18, move.y(), 1);
                int pass = cycle;
                runner.runOnMainSync(
                        () -> {
                            link.send("frame", move.x(), move.y(), 0, 1, 30, 98);
                            link.send("left", 0, 0, 0, 0, 0, 0);
                            link.send("right", 0, 0, 0, 0, 0, 0);
                            link.send("scroll", 0, 15, 0, 0, 0, 0);
                            link.send("frame", 0, 0, 0, 2, 30, 99);
                            link.send("drag", 0, 0, 0, 0, 0, 0);
                            link.send("frame", move.x(), move.y(), 0, 3, 30, 98);
                            if (pass == 1) link.send("up", 0, 0, 0, 0, 0, 0);
                            link.send("frame", 0, 0, 0, 4, 30, 98);
                        });
                SystemClock.sleep(280);
                assertEquals("Unexpected disconnect", 1, closed.getCount());
                assertFalse(armed.get());
            } finally {
                link.stop();
            }
            assertTrue(closed.await(3, TimeUnit.SECONDS));
        }
    }
}
