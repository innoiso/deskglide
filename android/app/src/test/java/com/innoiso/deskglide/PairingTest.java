package com.innoiso.deskglide;

import static org.junit.Assert.*;

import com.google.zxing.BarcodeFormat;
import com.google.zxing.common.BitMatrix;
import com.google.zxing.qrcode.QRCodeWriter;

import org.junit.Test;

import java.nio.ByteBuffer;
import java.util.Base64;

public class PairingTest {
    private static final String BODY =
            ".Glide-a1b2c3d4." + Base64.getEncoder().encodeToString(new byte[32]);
    private static final String ROUTED = "DG2" + BODY + ":56012:10.0.2.2,192.168.10.2";

    @Test
    public void singleUseOffersAndLegacyBonjour() {
        PairingCode code = PairingCode.parse(ROUTED);
        assertNotNull(code);
        assertEquals("Glide-a1b2c3d4", code.name);
        assertEquals(56012, code.port);
        assertEquals(2, code.addresses.size());
        assertEquals(32, code.key.length);
        assertTrue(PairingCode.parse("DG1" + BODY).addresses.isEmpty());
    }

    @Test
    public void rejectsUnsafeDestinations() {
        for (String address :
                new String[] {
                    "localhost",
                    "127.0.0.1",
                    "8.8.8.8",
                    "example.org",
                    "10.0.0.1:80",
                    "192.168.0.1,",
                    "10.0.0.1,10.0.0.1",
                    "10.0.0.01",
                    "172.32.0.1",
                    "192.168.999.2",
                    "10.0.0.1,10.0.0.2,10.0.0.3,10.0.0.4"
                }) assertNull(PairingCode.parse("DG2" + BODY + ":52001:" + address));
        for (String port : new String[] {"0", "65536", "443", "99999", "-1024", "200000"})
            assertNull(PairingCode.parse("DG2" + BODY + ":" + port + ":192.168.0.1"));
        for (String bad :
                new String[] {
                    null,
                    "",
                    "DG2" + BODY,
                    "DG1" + BODY + ":52001:10.0.0.1",
                    "https://example.com",
                    ROUTED + "\n",
                    ROUTED + " ",
                    ROUTED.replace("a1b2", "bad!"),
                    ROUTED.replace("=", "a"),
                    ROUTED.repeat(3)
                }) assertNull(PairingCode.parse(bad));
    }

    @Test
    public void paddedCameraFrameInAllOrientations() throws Exception {
        int side = 396, stride = 548, width = 528;
        BitMatrix matrix = new QRCodeWriter().encode(ROUTED, BarcodeFormat.QR_CODE, side, side);
        for (int rotation = 0; rotation < 4; rotation++) {
            ByteBuffer buffer = ByteBuffer.allocate(stride * side + 8);
            for (int i = 0; i < side; i++)
                for (int j = 0; j < side; j++) {
                    int x = i, y = j;
                    for (int n = 0; n < rotation; n++) {
                        int t = x;
                        x = side - y - 1;
                        y = t;
                    }
                    buffer.put(
                            8 + j * stride + i + (width - side) / 2,
                            (byte) (matrix.get(x, y) ? 16 : 235));
                }
            buffer.position(8);
            byte[] pixels = PairScanner.center(buffer, width, side, stride);
            assertEquals(56012, new PairScanner().decode(pixels, side).port);
            assertEquals(160 * 160, PairScanner.thumbnail(pixels, side).length);
        }
        assertNull(new PairScanner().decode(new byte[side * side], side));
    }

    @Test(expected = IllegalArgumentException.class)
    public void truncatedCameraPlane() {
        PairScanner.center(ByteBuffer.allocate(2), 640, 480, 640);
    }
}
