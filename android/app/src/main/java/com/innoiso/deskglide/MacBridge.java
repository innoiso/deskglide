package com.innoiso.deskglide;

import android.content.Context;
import android.net.LocalServerSocket;
import android.net.LocalSocket;
import android.os.Handler;
import android.os.Looper;
import android.os.SystemClock;
import android.system.Os;
import android.system.OsConstants;
import android.util.Base64;

import org.bouncycastle.tls.TlsClientProtocol;
import org.json.JSONObject;

import java.io.*;
import java.net.Socket;
import java.nio.charset.StandardCharsets;
import java.security.SecureRandom;
import java.util.Arrays;
import java.util.concurrent.ArrayBlockingQueue;
import java.util.concurrent.TimeUnit;

/**
 * Foreground-only control stream. Wi-Fi uses authenticated TLS. The optional developer tunnel uses
 * an ADB-only abstract UNIX socket and a separate nonce.
 */
final class MacBridge {
    interface Listener {
        void status(String text, boolean armed, boolean ended);
    }

    private final Handler ui = new Handler(Looper.getMainLooper());
    private final File offer;
    private final Listener listener;
    Runnable onTicket = () -> {};
    private final ArrayBlockingQueue<String> queue = new ArrayBlockingQueue<>(10);
    private final WifiDialer dialer;
    private LocalServerSocket server;
    private LocalSocket channel;
    private volatile boolean closed, linked;
    private volatile long ticket, lastReply;
    private long sequence;
    private boolean armed, inControl, adb;
    private final Runnable expire =
            () -> {
                if (!linked) end("Pairing timed out. Request a new Mac code.");
            };

    MacBridge(Context context, Listener l) {
        offer = new File(context.getFilesDir(), "deskglide-link");
        dialer = new WifiDialer(context.getApplicationContext());
        listener = l;
    }

    void start(PairingCode code) {
        ui.postDelayed(expire, 15000);
        new Thread(
                        () -> {
                            String problem =
                                    "Can’t reach your Mac. Use the same Wi-Fi and allow Local"
                                            + " Network access.";
                            try {
                                Socket socket = dialer.connect(code);
                                problem = "Pairing failed. Scan a fresh code on your Mac.";
                                TlsClientProtocol tls = SecureLink.connect(socket, code);
                                if (closed) return;
                                problem = "Mac disconnected. Pair again to continue.";
                                exchange(
                                        new BufferedReader(
                                                new InputStreamReader(
                                                        tls.getInputStream(),
                                                        StandardCharsets.UTF_8)),
                                        tls.getOutputStream());
                            } catch (Exception e) {
                                end(problem);
                            } finally {
                                Arrays.fill(code.key, (byte) 0);
                            }
                        },
                        "DeskGlide Wi-Fi")
                .start();
    }

    private static String random() {
        byte[] data = new byte[32];
        new SecureRandom().nextBytes(data);
        return Base64.encodeToString(data, Base64.NO_WRAP | Base64.NO_PADDING | Base64.URL_SAFE);
    }

    void startDebug() {
        if (!BuildConfig.DEBUG) {
            end("Developer mode is unavailable.");
            return;
        }
        adb = true;
        ui.postDelayed(expire, 120_000);
        new Thread(
                        () -> {
                            try {
                                String name = "deskglide-" + random(), key = random();
                                LocalServerSocket waiting;
                                synchronized (this) {
                                    if (closed) return;
                                    server = waiting = new LocalServerSocket(name);
                                    try (FileOutputStream file = new FileOutputStream(offer)) {
                                        file.write(
                                                (name + " " + key)
                                                        .getBytes(StandardCharsets.US_ASCII));
                                    }
                                }
                                LocalSocket incoming = waiting.accept();
                                synchronized (this) {
                                    if (closed) {
                                        incoming.close();
                                        return;
                                    }
                                    channel = incoming;
                                    offer.delete();
                                    server.close();
                                    server = null;
                                }
                                if (incoming.getPeerCredentials().getUid() != 2000)
                                    throw new IOException("ADB required");
                                incoming.setSoTimeout(3000);
                                BufferedReader reader =
                                        new BufferedReader(
                                                new InputStreamReader(
                                                        incoming.getInputStream(),
                                                        StandardCharsets.UTF_8));
                                if (!("DG1 " + key).equals(line(reader)))
                                    throw new IOException("Pairing failed");
                                incoming.setSoTimeout(1200);
                                exchange(reader, incoming.getOutputStream());
                            } catch (Exception e) {
                                end("Mac disconnected");
                            }
                        },
                        "DeskGlide ADB")
                .start();
    }

    private void exchange(Reader input, OutputStream output) throws Exception {
        new Thread(() -> writeLoop(output), "DeskGlide send").start();
        long lastTicket = 0;
        while (!closed) {
            JSONObject reply = new JSONObject(line(input));
            long next = reply.getLong("ticket");
            if (next <= lastTicket) throw new IOException("Stale reply");
            lastTicket = next;
            boolean control = reply.getBoolean("armed");
            long receivedAt = SystemClock.elapsedRealtime();
            lastReply = receivedAt;
            linked = true;
            // Update UI and authorization on the same queue as touch events. A press
            // that began in preview must never inherit a newly armed ticket.
            ui.post(
                    () -> {
                        if (closed || SystemClock.elapsedRealtime() - receivedAt > 400) return;
                        if (!inControl || control != armed) {
                            inControl = true;
                            armed = control;
                            ticket = 0;
                            listener.status(
                                    control ? "Mac control" : "Mac preview", control, false);
                        }
                        if (!closed) {
                            ticket = next;
                            onTicket.run();
                        }
                    });
        }
    }

    private static String line(Reader reader) throws IOException {
        StringBuilder b = new StringBuilder();
        while (b.length() < 256) {
            int c = reader.read();
            if (c < 0) throw new EOFException();
            if (c == '\n') return b.toString();
            b.append((char) c);
        }
        throw new IOException("Invalid response");
    }

    private void writeLoop(OutputStream stream) {
        try {
            while (!closed) {
                String message = queue.poll(200, TimeUnit.MILLISECONDS);
                if (linked && SystemClock.elapsedRealtime() - lastReply > 950)
                    throw new IOException("Receiver timeout");
                if (message != null && !closed) {
                    stream.write(message.getBytes(StandardCharsets.US_ASCII));
                    stream.flush();
                }
            }
        } catch (Exception e) {
            end("Lost Mac link");
        }
    }

    // Only the UI thread publishes events, in order. Never re-tag a queued event after a stall.
    void send(String kind, double dx, double dy, int issue, int count, int fps, int confidence) {
        send(kind, dx, dy, issue, count, fps, confidence, false);
    }

    void touch(double dx, double dy, int count, boolean paused) {
        send("frame", dx, dy, paused ? Optics.PAUSED : 0, count, 0, 0, true);
    }

    private void send(
            String kind,
            double dx,
            double dy,
            int issue,
            int count,
            int fps,
            int confidence,
            boolean touch) {
        long reply = ticket;
        if (!linked || closed || reply == 0 || SystemClock.elapsedRealtime() - lastReply > 400)
            return;
        String wire =
                "{\"n\":"
                        + (++sequence)
                        + ",\"ticket\":"
                        + reply
                        + ",\"kind\":\""
                        + kind
                        + "\",\"dx\":"
                        + dx
                        + ",\"dy\":"
                        + dy
                        + ",\"issue\":"
                        + issue
                        + ",\"count\":"
                        + count
                        + ",\"fps\":"
                        + fps
                        + ",\"confidence\":"
                        + confidence
                        + (touch ? ",\"touch\":true" : "")
                        + "}\n";
        if (!queue.offer(wire)) end("Mac link too slow");
    }

    void stop() {
        end("Link closed");
    }

    private synchronized void end(String message) {
        if (closed) return;
        closed = true;
        linked = false;
        ui.removeCallbacks(expire);
        queue.clear();
        if (adb) offer.delete();
        if (server != null) {
            try {
                Os.shutdown(server.getFileDescriptor(), OsConstants.SHUT_RDWR);
            } catch (Exception ignored) {
            }
            try {
                server.close();
            } catch (IOException ignored) {
            }
        }
        try {
            if (channel != null) channel.close();
        } catch (IOException ignored) {
        }
        // Socket.close can block on a network stack. Keep Stop responsive while it shuts down.
        if (!adb) new Thread(dialer::cancel, "DeskGlide disconnect").start();
        ui.post(() -> listener.status(message, false, true));
    }
}
