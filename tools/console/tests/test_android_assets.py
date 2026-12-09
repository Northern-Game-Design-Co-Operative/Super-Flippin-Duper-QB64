"""Exercise asset staging on a JVM; Android lifecycle/device QA remains separate."""
import pathlib
import shutil
import subprocess
import tempfile
import unittest


ROOT = pathlib.Path(__file__).resolve().parents[1]
STUBS = {
    "android/util/Log.java": """
package android.util;
public class Log {
    public static int e(String tag, String message, Throwable error) { return 0; }
}
""",
    "android/content/res/AssetManager.java": """
package android.content.res;
import java.io.*;
import org.libsdl.app.SDLActivity;
public class AssetManager {
    public String[] list(String name) throws IOException {
        if (SDLActivity.fail) throw new IOException("test storage failure");
        String[] names = new File(SDLActivity.assets, name).list();
        return names == null ? new String[0] : names;
    }
    public InputStream open(String name) throws IOException {
        return new FileInputStream(new File(SDLActivity.assets, name));
    }
}
""",
    "org/libsdl/app/SDLActivity.java": """
package org.libsdl.app;
import java.io.File;
import android.content.res.AssetManager;
public class SDLActivity {
    public static File assets, files;
    public static boolean loaded, fail;
    public File getFilesDir() { return files; }
    public AssetManager getAssets() { return new AssetManager(); }
    public void loadLibraries() { loaded = true; }
}
""",
    "AssetChecks.java": """
import java.nio.file.*;
import org.libsdl.app.SDLActivity;
import com.jdvideogameproductions.qb64.GameActivity;
public class AssetChecks {
    public static void main(String[] args) throws Exception {
        Path root = Paths.get(args[0]);
        Path assets = root.resolve("assets");
        Path files = root.resolve("files");
        Files.createDirectories(assets.resolve("game/nested"));
        Files.createDirectories(files);
        Files.write(assets.resolve("game/nested/data.txt"), "original".getBytes("UTF-8"));
        SDLActivity.assets = assets.toFile();
        SDLActivity.files = files.toFile();
        GameActivity game = new GameActivity();
        game.loadLibraries();
        assert SDLActivity.loaded;
        Path installed = files.resolve("nested/data.txt");
        assert new String(Files.readAllBytes(installed), "UTF-8").equals("original");

        // App-owned save data must survive later launches and asset revisions.
        Files.write(installed, "saved game".getBytes("UTF-8"));
        Files.write(assets.resolve("game/nested/data.txt"), "updated".getBytes("UTF-8"));
        game.loadLibraries();
        assert new String(Files.readAllBytes(installed), "UTF-8").equals("saved game");

        // A file/directory collision must stop startup, not launch broken gameplay.
        Files.delete(installed);
        Files.createDirectory(installed);
        SDLActivity.loaded = false;
        try {
            game.loadLibraries();
            throw new AssertionError("Expected asset failure");
        } catch (IllegalStateException expected) {
            assert expected.getCause() instanceof java.io.IOException;
        }
        assert !SDLActivity.loaded;

        // Storage failure must also prevent native startup; retry can succeed.
        Files.delete(installed);
        SDLActivity.fail = true;
        try {
            game.loadLibraries();
            throw new AssertionError("Expected storage failure");
        } catch (IllegalStateException expected) {}
        assert !SDLActivity.loaded;
        SDLActivity.fail = false;
        game.loadLibraries();
        assert SDLActivity.loaded && Files.isRegularFile(installed);
        try (java.util.stream.Stream<Path> paths = Files.walk(files)) {
            assert paths.noneMatch(path -> path.getFileName().toString().startsWith(".asset-"));
        }
        System.out.println("Android asset staging checks passed");
    }
}
""",
}


class AssetTests(unittest.TestCase):
    @unittest.skipUnless(shutil.which("javac") and shutil.which("java"), "JDK required")
    def test_staging_and_failed_startup(self):
        with tempfile.TemporaryDirectory(prefix="qb64-asset-test-") as temporary:
            stage = pathlib.Path(temporary)
            sources = []
            for relative, text in STUBS.items():
                source = stage / relative
                source.parent.mkdir(parents=True, exist_ok=True)
                source.write_text(text)
                sources.append(source)
            subprocess.run(["javac", "--release", "8", "-d", str(stage),
                            *map(str, sources), str(ROOT / "GameActivity.java")], check=True)
            subprocess.run(["java", "-ea", "-cp", str(stage), "AssetChecks", str(stage)], check=True)


if __name__ == "__main__":
    unittest.main()
