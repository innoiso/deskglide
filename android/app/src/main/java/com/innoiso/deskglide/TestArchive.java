package com.innoiso.deskglide;

import android.content.Context;

import java.io.*;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.text.DateFormat;
import java.util.*;

/** Explicit tests only. A canceled run never destroys an earlier successful report or clip. */
final class TestArchive {
    record Entry(File report, File clip) {
        long time() {
            return Math.max(report.lastModified(), clip.lastModified());
        }

        String title() {
            String date =
                    DateFormat.getDateTimeInstance(DateFormat.SHORT, DateFormat.MEDIUM)
                            .format(new Date(time()));
            return date + (clip.isFile() ? "  ·  Video" : "  ·  Report");
        }

        String read() {
            if (!report.isFile()) return "Earlier recording · no matching report.";
            try {
                return new String(Files.readAllBytes(report.toPath()), StandardCharsets.UTF_8);
            } catch (IOException ignored) {
                return "Report unavailable.";
            }
        }

        boolean delete() {
            return (!clip.exists() || clip.delete()) && (!report.exists() || report.delete());
        }
    }

    private static File folder(Context c) {
        return new File(c.getNoBackupFilesDir(), "tests");
    }

    static Entry entry(Context c, String id) {
        return new Entry(new File(folder(c), id + ".txt"), new File(folder(c), id + ".mp4"));
    }

    static File directory(Context c) throws IOException {
        File directory = folder(c);
        if (!directory.isDirectory() && !directory.mkdirs() && !directory.isDirectory())
            throw new IOException("Cannot create test archive");
        return directory;
    }

    static void save(Context c, Trial trial) throws IOException {
        directory(c);
        Files.write(
                entry(c, trial.id).report().toPath(),
                trial.evidence().getBytes(StandardCharsets.UTF_8));
    }

    static List<Entry> list(Context c) {
        List<Entry> items = new ArrayList<>();
        String[] names = folder(c).list();
        Set<String> seen = new HashSet<>();
        if (names != null)
            for (String name : names) {
                if (!name.matches("test-[a-f0-9-]{36}\\.(txt|mp4)")) continue;
                String id = name.substring(0, name.lastIndexOf('.'));
                if (seen.add(id)) items.add(entry(c, id));
            }
        // Preserve the prototype's single recording if the APK is upgraded in place.
        File previous = new File(c.getNoBackupFilesDir(), "last-camera-check.mp4");
        if (previous.isFile()) items.add(new Entry(new File(folder(c), "legacy.txt"), previous));
        items.sort(Comparator.comparingLong(Entry::time).reversed());
        return items;
    }
}
