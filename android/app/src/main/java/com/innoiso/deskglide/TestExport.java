package com.innoiso.deskglide;

import android.content.ContentResolver;
import android.content.ContentValues;
import android.content.Context;
import android.net.Uri;
import android.provider.MediaStore;

import java.io.*;
import java.nio.file.Files;
import java.text.SimpleDateFormat;
import java.util.Date;
import java.util.List;
import java.util.Locale;
import java.util.zip.ZipEntry;
import java.util.zip.ZipOutputStream;

/** Only an explicit Save action copies completed tests out of private storage. */
final class TestExport {
    private TestExport() {}

    static void write(List<TestArchive.Entry> items, boolean video, OutputStream stream)
            throws IOException {
        try (ZipOutputStream out = new ZipOutputStream(stream)) {
            boolean any = false;
            for (TestArchive.Entry item : items) {
                if (item.report().isFile()) {
                    add(out, item.report());
                    any = true;
                }
                if (video && item.clip().isFile()) {
                    add(out, item.clip());
                    any = true;
                }
            }
            if (!any) throw new IOException("No matching tests");
        }
    }

    private static void add(ZipOutputStream out, File source) throws IOException {
        ZipEntry entry = new ZipEntry(source.getName());
        entry.setTime(source.lastModified());
        out.putNextEntry(entry);
        Files.copy(source.toPath(), out);
        out.closeEntry();
    }

    static Uri save(Context context, List<TestArchive.Entry> items, boolean video)
            throws IOException {
        ContentResolver resolver = context.getContentResolver();
        String timestamp = new SimpleDateFormat("yyyyMMdd-HHmmss", Locale.ROOT).format(new Date());
        ContentValues meta = new ContentValues();
        meta.put(
                MediaStore.MediaColumns.DISPLAY_NAME,
                "DeskGlide-" + (video ? "tests-" : "reports-") + timestamp + ".zip");
        meta.put(MediaStore.MediaColumns.MIME_TYPE, "application/zip");
        meta.put(MediaStore.MediaColumns.IS_PENDING, 1);
        Uri uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, meta);
        if (uri == null) throw new IOException("Could not open Downloads");
        try {
            OutputStream out = resolver.openOutputStream(uri);
            if (out == null) throw new IOException("Could not write to Downloads");
            write(items, video, out);
            meta.clear();
            meta.put(MediaStore.MediaColumns.IS_PENDING, 0);
            if (resolver.update(uri, meta, null, null) != 1)
                throw new IOException("Could not save ZIP");
            return uri;
        } catch (IOException | RuntimeException e) {
            resolver.delete(uri, null, null);
            throw e;
        }
    }
}
