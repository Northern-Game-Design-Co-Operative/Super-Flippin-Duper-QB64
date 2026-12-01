package com.jdvideogameproductions.qb64;

import android.os.Bundle;
import android.util.Log;
import org.libsdl.app.SDLActivity;
import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;

public final class GameActivity extends SDLActivity {
    @Override
    protected void onCreate(Bundle state) {
        try {
            for (String asset : getAssets().list("game")) {
                installAsset("game/" + asset, new File(getFilesDir(), asset));
            }
        } catch (IOException error) {
            Log.e("QB64", "Could not install game assets", error);
        }
        super.onCreate(state);
    }

    private void installAsset(String name, File destination) throws IOException {
        String[] children = getAssets().list(name);
        if (children.length != 0) {
            if (!destination.isDirectory() && !destination.mkdirs()) {
                throw new IOException("Cannot create " + destination);
            }
            for (String child : children) {
                installAsset(name + "/" + child, new File(destination, child));
            }
            return;
        }
        if (destination.exists()) {
            return;
        }
        File temporary = File.createTempFile(".asset-", ".tmp", destination.getParentFile());
        try {
            try (InputStream input = getAssets().open(name);
                 FileOutputStream output = new FileOutputStream(temporary)) {
                byte[] buffer = new byte[16384];
                for (int length; (length = input.read(buffer)) != -1; ) {
                    output.write(buffer, 0, length);
                }
            }
            if (!temporary.renameTo(destination)) {
                throw new IOException("Cannot install " + destination);
            }
        } finally {
            temporary.delete();
        }
    }
}
