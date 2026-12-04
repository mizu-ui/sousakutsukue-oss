package jp.novelwork.stage8;

import android.content.Context;
import android.content.Intent;
import android.database.Cursor;
import android.database.MatrixCursor;
import android.net.Uri;
import android.os.Binder;
import android.os.CancellationSignal;
import android.os.ParcelFileDescriptor;
import android.provider.DocumentsContract;
import android.provider.DocumentsProvider;
import android.util.Log;
import java.io.File;
import java.io.FileNotFoundException;
import java.io.FileOutputStream;
import java.io.IOException;

/** Synthetic provider. Test-only APK with no production data or dependencies. */
public final class FaultDocuments extends DocumentsProvider {
    private static final String AUTHORITY = "jp.novelwork.stage8.documents";
    private static final String ROOT = "root";
    private static final String DENIED = "denied";
    private static final String REVOKED = "revoked";
    private static final String BAD_DB = "bad-db";
    private static final String BAD_ZIP = "bad-zip";
    private static final String TITLE = "Stage8 faults";

    @Override public boolean onCreate() { return true; }

    @Override public Cursor queryRoots(String[] projection) {
        MatrixCursor cursor = new MatrixCursor(projection != null ? projection : new String[] {
                DocumentsContract.Root.COLUMN_ROOT_ID, DocumentsContract.Root.COLUMN_DOCUMENT_ID,
                DocumentsContract.Root.COLUMN_TITLE, DocumentsContract.Root.COLUMN_FLAGS,
                DocumentsContract.Root.COLUMN_MIME_TYPES,
        });
        cursor.newRow()
                .add(DocumentsContract.Root.COLUMN_ROOT_ID, ROOT)
                .add(DocumentsContract.Root.COLUMN_DOCUMENT_ID, ROOT)
                .add(DocumentsContract.Root.COLUMN_TITLE, TITLE)
                .add(DocumentsContract.Root.COLUMN_FLAGS, DocumentsContract.Root.FLAG_LOCAL_ONLY
                        | DocumentsContract.Root.FLAG_SUPPORTS_CREATE | (1 << 4))
                .add(DocumentsContract.Root.COLUMN_MIME_TYPES, "*/*");
        return cursor;
    }

    private MatrixCursor documentCursor(String[] projection) {
        return new MatrixCursor(projection != null ? projection : new String[] {
                DocumentsContract.Document.COLUMN_DOCUMENT_ID,
                DocumentsContract.Document.COLUMN_DISPLAY_NAME,
                DocumentsContract.Document.COLUMN_MIME_TYPE,
                DocumentsContract.Document.COLUMN_FLAGS,
        });
    }

    private void document(MatrixCursor cursor, String id) {
        boolean root = ROOT.equals(id);
        String name = root ? TITLE : DENIED.equals(id) ? "stage8-denied.db"
                : BAD_DB.equals(id) ? "stage8-bad.db"
                : BAD_ZIP.equals(id) ? "stage8-bad.zip" : "stage8-revoked.db";
        cursor.newRow()
                .add(DocumentsContract.Document.COLUMN_DOCUMENT_ID, id)
                .add(DocumentsContract.Document.COLUMN_DISPLAY_NAME, name)
                .add(DocumentsContract.Document.COLUMN_MIME_TYPE, root
                        ? DocumentsContract.Document.MIME_TYPE_DIR : BAD_ZIP.equals(id) ? "application/zip" : "application/vnd.sqlite3")
                .add(DocumentsContract.Document.COLUMN_FLAGS, root
                        ? DocumentsContract.Document.FLAG_DIR_SUPPORTS_CREATE : 0);
    }

    @Override public Cursor queryDocument(String id, String[] projection) {
        MatrixCursor cursor = documentCursor(projection);
        document(cursor, id);
        return cursor;
    }

    @Override public Cursor queryChildDocuments(String parent, String[] projection, String order) {
        MatrixCursor cursor = documentCursor(projection);
        if (ROOT.equals(parent)) {
            document(cursor, DENIED);
            document(cursor, BAD_DB);
            document(cursor, BAD_ZIP);
        }
        return cursor;
    }

    @Override public boolean isChildDocument(String parent, String child) {
        return ROOT.equals(parent) && (DENIED.equals(child) || REVOKED.equals(child) || BAD_DB.equals(child) || BAD_ZIP.equals(child) || ROOT.equals(child));
    }

    @Override public String createDocument(String parent, String mime, String name)
            throws FileNotFoundException {
        if (!ROOT.equals(parent)) throw new FileNotFoundException();
        return name.endsWith(".zip") ? DENIED : REVOKED;
    }

    @Override public ParcelFileDescriptor openDocument(
            String id, String mode, CancellationSignal signal) throws FileNotFoundException {
        if ((BAD_DB.equals(id) || BAD_ZIP.equals(id)) && "r".equals(mode)) {
            File corrupt = new File(getContext().getCacheDir(), id);
            try (FileOutputStream output = new FileOutputStream(corrupt)) {
                output.write(new byte[]{0, 1, 2, 3});
            } catch (IOException error) {
                throw new FileNotFoundException("could not generate synthetic malformed input");
            }
            return ParcelFileDescriptor.open(corrupt, ParcelFileDescriptor.MODE_READ_ONLY);
        }
        if (DENIED.equals(id)) {
            Log.i("Stage8FaultDocuments", "denied " + mode);
            throw new SecurityException("synthetic permission denial");
        }
        if (!REVOKED.equals(id) || !mode.contains("w")) throw new FileNotFoundException();
        Context context = getContext();
        File file = new File(context.getCacheDir(), "synthetic-output");
        ParcelFileDescriptor output = ParcelFileDescriptor.open(file,
                ParcelFileDescriptor.MODE_CREATE | ParcelFileDescriptor.MODE_WRITE_ONLY
                        | ParcelFileDescriptor.MODE_TRUNCATE);
        Uri uri = DocumentsContract.buildTreeDocumentUri(AUTHORITY, ROOT);
        long identity = Binder.clearCallingIdentity();
        try {
            context.revokeUriPermission(uri,
                    Intent.FLAG_GRANT_READ_URI_PERMISSION | Intent.FLAG_GRANT_WRITE_URI_PERMISSION);
        } finally {
            Binder.restoreCallingIdentity(identity);
        }
        Log.i("Stage8FaultDocuments", "grant revoked after open");
        return output;
    }
}
