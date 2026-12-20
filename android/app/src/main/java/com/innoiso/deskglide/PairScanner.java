package com.innoiso.deskglide;

import com.google.zxing.BinaryBitmap;
import com.google.zxing.PlanarYUVLuminanceSource;
import com.google.zxing.ReaderException;
import com.google.zxing.common.HybridBinarizer;
import com.google.zxing.qrcode.QRCodeReader;

import java.nio.ByteBuffer;

/**
 * The scanner and tests consume the same square region of the luma plane, before tracker
 * downsampling.
 */
final class PairScanner {
    private final QRCodeReader reader = new QRCodeReader();

    static byte[] center(ByteBuffer bytes, int width, int height, int stride) {
        int side = Math.min(width, height);
        int left = (width - side) / 2, top = (height - side) / 2;
        if (side < 64
                || side > 2048
                || stride < width
                || (long) (top + side - 1) * stride + left + side > bytes.remaining())
            throw new IllegalArgumentException("Invalid camera plane");
        int base = bytes.position() + top * stride + left;
        byte[] square = new byte[side * side];
        for (int y = 0; y < side; y++) {
            bytes.position(base + y * stride);
            bytes.get(square, y * side, side);
        }
        return square;
    }

    PairingCode decode(byte[] luma, int side) {
        if (side < 64 || side > 2048 || luma.length != side * side) return null;
        try {
            PlanarYUVLuminanceSource image =
                    new PlanarYUVLuminanceSource(luma, side, side, 0, 0, side, side, false);
            return PairingCode.parse(
                    reader.decode(new BinaryBitmap(new HybridBinarizer(image))).getText());
        } catch (ReaderException | IllegalArgumentException ignored) {
            return null;
        } finally {
            reader.reset();
        }
    }

    static byte[] thumbnail(byte[] square, int side) {
        byte[] out = new byte[Optics.SIZE];
        for (int y = 0; y < Optics.SIDE; y++) {
            int offset = (y * side / Optics.SIDE) * side;
            for (int x = 0; x < Optics.SIDE; x++)
                out[y * Optics.SIDE + x] = square[offset + x * side / Optics.SIDE];
        }
        return out;
    }
}
