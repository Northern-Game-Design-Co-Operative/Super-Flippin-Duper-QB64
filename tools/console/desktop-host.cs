using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Management.Automation;
using System.Management.Automation.Runspaces;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Text;
using System.Windows.Forms;

[assembly: AssemblyTitle("Super Flippin Duper QB64")]
[assembly: AssemblyProduct("Super Flippin Duper QB64")]
[assembly: AssemblyDescription("QB64 console compiler with graphical and headless interfaces")]

internal static class DesktopHost
{
    [DllImport("kernel32.dll")] private static extern bool AttachConsole(uint processId);
    [DllImport("kernel32.dll")] private static extern IntPtr GetStdHandle(int kind);
    [DllImport("kernel32.dll")] private static extern uint GetFileType(IntPtr handle);

    private static void ConnectOutput()
    {
        // Preserve redirected pipes; never create a new console window.
        if (GetFileType(GetStdHandle(-11)) == 0) AttachConsole(0xffffffff);
        Console.SetOut(new StreamWriter(Console.OpenStandardOutput()) { AutoFlush = true });
        Console.SetError(new StreamWriter(Console.OpenStandardError()) { AutoFlush = true });
    }

    private static string RuntimeFiles(string root)
    {
        Assembly assembly = Assembly.GetExecutingAssembly();
        string directory = Path.Combine(root, ".build", "desktop", "runtime", assembly.ManifestModule.ModuleVersionId.ToString("N"));
        Directory.CreateDirectory(directory);
        foreach (string name in new[] { "desktop.ps1", "desktop-common.ps1", "desktop-theme.ps1", "android-device.ps1", "desktop-worker.ps1", "desktop-headless.ps1", "controller-mapping.ps1", "controller-mapping.json", "control-analysis.cs", "dependency-analysis.cs", "dependencies.ps1", "dependencies-desktop.ps1", "control-analysis.ps1", "control-analysis-worker.ps1", "control-analysis-desktop.ps1", "windows-bootstrap.ps1", "segmented-download.cs", "gsg-tools.ps1", "gsg-desktop.ps1", "gsg-distribution.ps1", "gsg-install.ps1", "go-menu.sh" })
        {
            string destination = Path.Combine(directory, name);
            // Assembly-specific directory prevents updates changing a running worker.
            if (File.Exists(destination)) continue;
            using (Stream input = assembly.GetManifestResourceStream(name))
            {
                if (input == null) throw new Exception("Missing embedded application file: " + name);
                string staged = destination + "." + Guid.NewGuid().ToString("N") + ".tmp";
                using (Stream output = File.Create(staged)) input.CopyTo(output);
                try { File.Move(staged, destination); }
                catch (IOException) { if (!File.Exists(destination)) throw; File.Delete(staged); }
            }
        }
        return directory;
    }

    private static string Quote(string value)
    {
        StringBuilder result = new StringBuilder("\"");
        int slashes = 0;
        foreach (char c in value)
        {
            if (c == '\\') { slashes++; continue; }
            result.Append('\\', c == '"' ? slashes * 2 + 1 : slashes);
            result.Append(c);
            slashes = 0;
        }
        return result.Append('\\', slashes * 2).Append('"').ToString();
    }

    [STAThread]
    private static int Main(string[] args)
    {
        bool headless = Array.Exists(args, a => a.Equals("--headless", StringComparison.OrdinalIgnoreCase) || a.Equals("-Headless", StringComparison.OrdinalIgnoreCase));
        bool selfTest = Array.Exists(args, a => a.Equals("--self-test", StringComparison.OrdinalIgnoreCase));
        bool help = Array.Exists(args, a => a.Equals("--help", StringComparison.OrdinalIgnoreCase) || a.Equals("-Help", StringComparison.OrdinalIgnoreCase));
        bool prepareTools = Array.Exists(args, a => a.Equals("--prepare-tools", StringComparison.OrdinalIgnoreCase) || a.Equals("-PrepareTools", StringComparison.OrdinalIgnoreCase));
        bool shareCompiler = Array.Exists(args, a => a.Equals("--share-compiler", StringComparison.OrdinalIgnoreCase) || a.Equals("-ShareCompiler", StringComparison.OrdinalIgnoreCase));
        headless = headless || prepareTools || shareCompiler || Array.Exists(args, a => a.Equals("--analyze-dependencies", StringComparison.OrdinalIgnoreCase) || a.Equals("-AnalyzeDependencies", StringComparison.OrdinalIgnoreCase));
        bool quiet = headless || selfTest || help;
        if (quiet) ConnectOutput();
        try
        {
            Dictionary<string, string> values = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
            HashSet<string> flags = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            foreach (string flag in new[] { "headless", "selftest", "help", "check", "nosetup", "overwrite", "preparetools", "sharecompiler", "analyzedependencies", "nobuildcache" }) flags.Add(flag);
            for (int i = 0; i < args.Length; i++)
            {
                string key = args[i].TrimStart('-').Replace("-", "").ToLowerInvariant();
                if (flags.Contains(key)) { values[key] = "true"; continue; }
                if (key == "source" || key == "target" || key == "demo" || key == "assets" || key == "distro" || key == "output" || key == "name" || key == "delivery" || key == "sdcard" || key == "artworkfile" || key == "controlsfile" || key == "device" || key == "dependenciesfile" || key == "jobs")
                {
                    if (++i >= args.Length) throw new Exception("Missing value for " + key);
                    values[key] = args[i];
                }
                else if (!args[i].StartsWith("-") && !values.ContainsKey("source")) values["source"] = args[i];
                else throw new Exception("Unknown option: " + args[i]);
            }
            if (help)
            {
                Console.WriteLine("Super Flippin Duper QB64\n\nDouble-click the EXE for the graphical compiler.\n\nHeadless examples:\n  SuperFlippinDuperQB64.exe --headless --demo wav-raiders --target go --output \"WAV Raiders.zip\"\n  SuperFlippinDuperQB64.exe --headless --source \"game.bas\" --target iircade --output \"game.apk\"\n\nTargets: --target go, iircade, chromecast (Chromecast with Google TV)\nShare compiler: --share-compiler --output Compiler.zip\nZIP/APK builds: --output FILE (.zip or .apk)\nChromecast install and run: --target chromecast --delivery device --device IP:PORT (no --output needed)\nGSG direct install: --delivery sd --sd-card ROOT --overwrite\nGSG game installer ZIP: --delivery bundle --output FILE.zip\nDependency diagnostics: --analyze-dependencies --source FILE.bas [--dependencies-file REPORT.json]\nController mapping: --controls-file FILE.json\nOptional GSG menu images: --artwork-file FILE.json (slot-to-path object)\nOptions: --name NAME, --overwrite, --assets FOLDER, --distro NAME, --check, --no-setup, --jobs auto|N, --no-build-cache\n--prepare-tools --target go (or iircade/chromecast) prepares tools without compiling.\nFirst build installs WSL and Debian 12 automatically; Windows may request administrator approval.\nExit code 3010 means restart Windows and rerun.\n--check validates without building or downloading.\n--self-test checks the interface without displaying windows.\nExit code 0 means success; nonzero means failure.");
                return 0;
            }
            string root = AppDomain.CurrentDomain.BaseDirectory;
            Environment.SetEnvironmentVariable("SFD_QB64_EXE", Assembly.GetExecutingAssembly().Location);
            bool installer = File.Exists(Path.Combine(root, "gsg-bundle.json"));
            string bundleRoot = root;
            if (installer && headless) throw new Exception("This is a game installer. Double-click Install game.exe and choose the SD card.");
            if (File.Exists(Path.Combine(root, "compiler", "tools", "console", "build.sh"))) root = Path.Combine(root, "compiler");
            if (!installer && !File.Exists(Path.Combine(root, "tools", "console", "build.sh")))
                throw new Exception("Compiler support files are missing. Extract the whole ZIP and keep the compiler folder beside the EXE.");
            Environment.SetEnvironmentVariable("SFD_QB64_ROOT", root);
            string runtime = RuntimeFiles(root);
            if (headless)
            {
                List<string> command = new List<string> { "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", Path.Combine(runtime, "desktop-headless.ps1") };
                foreach (string key in new[] { "source", "target", "demo", "assets", "distro", "name", "delivery", "sdcard", "artworkfile", "controlsfile", "device", "dependenciesfile", "jobs" })
                    if (values.ContainsKey(key)) { command.Add("-" + key); command.Add(values[key]); }
                if (values.ContainsKey("output")) { command.Add("-OutputFile"); command.Add(values["output"]); }
                if (prepareTools) command.Add("-PrepareTools");
                if (shareCompiler) command.Add("-ShareCompiler");
                foreach (string key in new[] { "check", "nosetup", "overwrite", "analyzedependencies", "nobuildcache" }) if (values.ContainsKey(key)) command.Add("-" + key);
                ProcessStartInfo start = new ProcessStartInfo(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.System), "WindowsPowerShell", "v1.0", "powershell.exe"));
                start.Arguments = string.Join(" ", command.ConvertAll(Quote).ToArray());
                start.UseShellExecute = false;
                start.CreateNoWindow = true;
                start.RedirectStandardOutput = true;
                start.RedirectStandardError = true;
                using (Process process = new Process { StartInfo = start })
                {
                    process.OutputDataReceived += (s, e) => { if (e.Data != null) Console.Out.WriteLine(e.Data); };
                    process.ErrorDataReceived += (s, e) => { if (e.Data != null) Console.Error.WriteLine(e.Data); };
                    process.Start();
                    process.BeginOutputReadLine();
                    process.BeginErrorReadLine();
                    process.WaitForExit();
                    return process.ExitCode;
                }
            }
            if (!selfTest && (values.ContainsKey("demo") || values.ContainsKey("target") || values.ContainsKey("assets") || values.ContainsKey("distro") || values.ContainsKey("check") || values.ContainsKey("nosetup") || values.ContainsKey("output") || values.ContainsKey("overwrite") || values.ContainsKey("name") || values.ContainsKey("delivery") || values.ContainsKey("sdcard") || values.ContainsKey("artworkfile") || values.ContainsKey("controlsfile") || values.ContainsKey("device") || values.ContainsKey("dependenciesfile")))
                throw new Exception("Use --headless for command-line build options, or choose your source and target in the window.");
            var initial = InitialSessionState.CreateDefault();
            initial.ExecutionPolicy = Microsoft.PowerShell.ExecutionPolicy.Bypass;
            using (var runspace = RunspaceFactory.CreateRunspace(initial))
            {
                runspace.ApartmentState = System.Threading.ApartmentState.STA;
                runspace.ThreadOptions = PSThreadOptions.UseCurrentThread;
                runspace.Open();
                using (var shell = PowerShell.Create())
                {
                    shell.Runspace = runspace;
                    shell.AddCommand(Path.Combine(runtime, installer ? "gsg-install.ps1" : "desktop.ps1"));
                    if (installer) shell.AddParameter("BundleRoot", bundleRoot);
                    if (values.ContainsKey("source")) shell.AddParameter("Source", values["source"]);
                    if (selfTest) shell.AddParameter("ValidateUi");
                    var output = shell.Invoke();
                    if (shell.InvocationStateInfo.State == PSInvocationState.Failed)
                        throw shell.InvocationStateInfo.Reason ?? new Exception("The compiler window could not start.");
                    if (selfTest) foreach (var line in output) Console.WriteLine(line);
                }
            }
            return 0;
        }
        catch (Exception error)
        {
            if (quiet) Console.Error.WriteLine("ERROR: " + error.Message);
            else MessageBox.Show(error.Message, "Super Flippin Duper QB64", MessageBoxButtons.OK, MessageBoxIcon.Error);
            return 1;
        }
    }
}
