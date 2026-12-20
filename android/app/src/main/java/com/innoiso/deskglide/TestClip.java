package com.innoiso.deskglide;

import android.content.Context;
import android.media.*;
import android.os.SystemClock;

import java.io.*;
import java.nio.ByteBuffer;
import java.nio.file.*;
import java.util.Arrays;

/**
 * Only used by the explicit Record test action. The encoder sees the very same 160×160 luminance
 * crop as the tracker, rather than another camera stream. Neutral chroma, no microphone,
 * app-private destination, separate file for every completed test.
 */
final class TestClip {
    static File file(Context c) {
        for (TestArchive.Entry item : TestArchive.list(c))
            if (item.clip().isFile()) return item.clip();
        return new File(c.getNoBackupFilesDir(), "last-camera-check.mp4");
    }

    static File draft(Context c) {
        return new File(c.getNoBackupFilesDir(), "camera-check.part");
    }

    private final File path, temp;
    private final MediaCodec.BufferInfo bufferInfo = new MediaCodec.BufferInfo();
    private final byte[] gray = new byte[Optics.SIZE * 3 / 2];
    private MediaCodec codec;
    private MediaMuxer mux;
    private int track = -1, encoded;
    private long last = -1;
    private boolean eos;

    TestClip(Context c, int rotation, String id) throws IOException {
        TestArchive.directory(c);
        path = TestArchive.entry(c, id).clip();
        temp = draft(c);
        Arrays.fill(gray, Optics.SIZE, gray.length, (byte) 128);
        try {
            MediaFormat format =
                    MediaFormat.createVideoFormat(
                            MediaFormat.MIMETYPE_VIDEO_AVC, Optics.SIDE, Optics.SIDE);
            format.setInteger(
                    MediaFormat.KEY_COLOR_FORMAT,
                    MediaCodecInfo.CodecCapabilities.COLOR_FormatYUV420Flexible);
            format.setInteger(MediaFormat.KEY_BIT_RATE, 1_200_000);
            format.setInteger(MediaFormat.KEY_FRAME_RATE, 30);
            format.setInteger(MediaFormat.KEY_I_FRAME_INTERVAL, 1);
            format.setInteger(MediaFormat.KEY_MAX_B_FRAMES, 0);
            format.setInteger(MediaFormat.KEY_COLOR_RANGE, MediaFormat.COLOR_RANGE_FULL);
            codec = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_VIDEO_AVC);
            codec.configure(format, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE);
            codec.start();
            mux =
                    new MediaMuxer(
                            temp.getAbsolutePath(), MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4);
            mux.setOrientationHint(rotation);
        } catch (Exception e) {
            abort();
            throw new IOException("Cannot start local encoder.", e);
        }
    }

    void add(byte[] luma, double seconds) throws IOException {
        drain(0);
        int index = codec.dequeueInputBuffer(4000);
        if (index < 0) return;
        long timestamp = Math.max(last + 1, Math.round(seconds * 1_000_000));
        // Flexible YUV buffers can have row padding. Fill planes directly.
        Image image = codec.getInputImage(index);
        if (image != null) {
            Image.Plane[] planes = image.getPlanes();
            for (int i = 0; i < 3; i++) {
                Image.Plane p = planes[i];
                int n = i == 0 ? Optics.SIDE : Optics.SIDE / 2;
                ByteBuffer dest = p.getBuffer();
                int origin = dest.position();
                for (int y = 0; y < n; y++) {
                    int row = origin + y * p.getRowStride();
                    if (p.getPixelStride() == 1) {
                        dest.position(row);
                        if (i == 0) dest.put(luma, y * n, n);
                        else dest.put(gray, Optics.SIZE, n);
                    } else {
                        for (int x = 0; x < n; x++)
                            dest.put(
                                    row + x * p.getPixelStride(),
                                    i == 0 ? luma[y * n + x] : (byte) 128);
                    }
                }
            }
        } else {
            ByteBuffer dest = codec.getInputBuffer(index);
            if (dest == null || dest.capacity() < gray.length)
                throw new IOException("Invalid encoder input");
            System.arraycopy(luma, 0, gray, 0, Optics.SIZE);
            dest.clear();
            dest.put(gray);
        }
        codec.queueInputBuffer(index, 0, gray.length, timestamp, 0);
        last = timestamp;
        drain(0);
    }

    private void drain(long timeout) {
        while (!eos) {
            int output = codec.dequeueOutputBuffer(bufferInfo, timeout);
            if (output == MediaCodec.INFO_TRY_AGAIN_LATER) return;
            if (output == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                track = mux.addTrack(codec.getOutputFormat());
                mux.start();
                continue;
            }
            if (output < 0) return;
            try {
                if (bufferInfo.size > 0
                        && (bufferInfo.flags & MediaCodec.BUFFER_FLAG_CODEC_CONFIG) == 0) {
                    ByteBuffer data = codec.getOutputBuffer(output);
                    if (data == null || track < 0)
                        throw new IllegalStateException("Missing video stream");
                    mux.writeSampleData(track, data, bufferInfo);
                    encoded++;
                }
                eos = (bufferInfo.flags & MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0;
            } finally {
                codec.releaseOutputBuffer(output, false);
            }
        }
    }

    int finish() throws IOException {
        try {
            drain(0);
            int index = codec.dequeueInputBuffer(200_000);
            if (index < 0) throw new IOException("Encoder stalled");
            codec.queueInputBuffer(
                    index, 0, 0, last + 33_333, MediaCodec.BUFFER_FLAG_END_OF_STREAM);
            long deadline = SystemClock.elapsedRealtime() + 1500;
            while (!eos && SystemClock.elapsedRealtime() < deadline) drain(10_000);
            if (!eos || encoded < 30 || last < 9_500_000)
                throw new IOException("Incomplete recording");
            mux.stop();
            mux.release();
            mux = null;
            Files.move(temp.toPath(), path.toPath(), StandardCopyOption.ATOMIC_MOVE);
            return encoded;
        } finally {
            abort();
        }
    }

    void abort() {
        if (codec != null) {
            try {
                codec.release();
            } catch (RuntimeException ignored) {
            }
            codec = null;
        }
        if (mux != null) {
            try {
                mux.release();
            } catch (RuntimeException ignored) {
            }
            mux = null;
        }
        Arrays.fill(gray, (byte) 0);
        if (temp.exists()) temp.delete();
    }
}
