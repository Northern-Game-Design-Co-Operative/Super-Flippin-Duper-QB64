param([string]$OutputExe, [switch]$Package)
$ErrorActionPreference = 'Stop'
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
if (-not $OutputExe) { $OutputExe = Join-Path $root 'SuperFlippinDuperQB64.exe' }
$OutputExe = [IO.Path]::GetFullPath($OutputExe)
# Keep archive staging short enough for Windows PowerShell's legacy path limit,
# including when this checkout lives below .codex/worktrees.
$work = Join-Path ([IO.Path]::GetTempPath()) ('sfdqb-' + [Guid]::NewGuid().ToString('N').Substring(0,12))
$null = New-Item -ItemType Directory -Path $work -Force
$stagedExe = Join-Path $work 'SuperFlippinDuperQB64.exe'
$settings = New-Object CodeDom.Compiler.CompilerParameters
$settings.GenerateExecutable = $true
$settings.OutputAssembly = $stagedExe
$settings.CompilerOptions = '/target:winexe /platform:x64 /optimize+'
$icon = Join-Path $root 'source/qb64.ico'
if (Test-Path -LiteralPath $icon) { $settings.CompilerOptions += ' /win32icon:"' + $icon + '"' }
foreach ($reference in @('System.dll', 'System.Core.dll', 'System.Windows.Forms.dll', [Management.Automation.PowerShell].Assembly.Location)) {
    $null = $settings.ReferencedAssemblies.Add($reference)
}
foreach ($name in @('desktop.ps1', 'desktop-common.ps1', 'desktop-theme.ps1', 'android-device.ps1', 'desktop-worker.ps1', 'desktop-headless.ps1', 'controller-mapping.ps1', 'controller-mapping.json', 'control-analysis.cs', 'dependency-analysis.cs', 'dependencies.ps1', 'dependencies-desktop.ps1', 'control-analysis.ps1', 'control-analysis-worker.ps1', 'control-analysis-desktop.ps1', 'windows-bootstrap.ps1', 'segmented-download.cs', 'gsg-tools.ps1', 'gsg-desktop.ps1', 'gsg-distribution.ps1', 'gsg-install.ps1', 'go-menu.sh')) {
    $null = $settings.EmbeddedResources.Add((Join-Path $PSScriptRoot $name))
}
$provider = New-Object Microsoft.CSharp.CSharpCodeProvider
try { $compiled = $provider.CompileAssemblyFromFile($settings, (Join-Path $PSScriptRoot 'desktop-host.cs')) }
finally { $provider.Dispose() }
if ($compiled.Errors.HasErrors) { throw (($compiled.Errors | ForEach-Object { $_.ToString() }) -join "`n") }
$null = New-Item -ItemType Directory -Path (Split-Path -Parent $OutputExe) -Force
Copy-Item -LiteralPath $stagedExe -Destination $OutputExe -Force
if (-not $Package) { Write-Output $OutputExe; exit 0 }

# Ship the GSG cross-compiler, including its upstream licence notices, so a friend
# does not repeat the slow Zig download. Android SDK/NDK tools remain separate.
$wslOptions = @()
if ($env:QB64_WSL_DISTRO) { $wslOptions = @('--distribution', $env:QB64_WSL_DISTRO) }
$linuxRoot = & wsl.exe @wslOptions --exec wslpath -a $root
if ($LASTEXITCODE -ne 0) { throw 'WSL could not locate the source tree for tool bundling.' }
& wsl.exe @wslOptions --exec bash "$($linuxRoot.Trim())/tools/console/bundle-go-tools.sh"
if ($LASTEXITCODE -ne 0) { throw 'GSG tool bundling failed; no release ZIP was replaced.' }
& wsl.exe @wslOptions --exec python3 -u "$($linuxRoot.Trim())/tools/console/build_host.py" --if-needed --bundle "$($linuxRoot.Trim())/.build/desktop/bundled-tools/qb64-host"
if ($LASTEXITCODE -ne 0) { throw 'Verified host compiler bundling failed; no release ZIP was replaced.' }

Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem
$bundle = Join-Path $work 'Super Flippin Duper QB64'
$null = New-Item -ItemType Directory -Path $bundle -Force
Copy-Item -LiteralPath $stagedExe -Destination (Join-Path $bundle 'SuperFlippinDuperQB64.exe')
$bundledTools = Join-Path $bundle 'compiler/bundled-tools'
$null = New-Item -ItemType Directory -Path $bundledTools -Force
foreach ($name in @('zig-x86_64-linux-0.15.2.tar.xz', 'zig-x86_64-linux-0.15.2.tar.xz.sha256')) {
    Copy-Item -LiteralPath (Join-Path $root ".build/desktop/bundled-tools/$name") -Destination $bundledTools
}

Copy-Item -LiteralPath (Join-Path $root '.build/desktop/bundled-tools/qb64-host') -Destination $bundledTools -Recurse

# Copy the current compiler sources, including local edits, but never caches,
# signing keys, installed SDKs, credentials, or device data.
$files = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
Push-Location -LiteralPath $root
try {
    $tracked = & git -c core.quotepath=false ls-files
    if ($LASTEXITCODE -ne 0) { throw 'Could not enumerate the compiler source files.' }
    foreach ($file in $tracked) {
        if ($file -match '^(internal/|source/|licenses/)' -or $file -in @('COPYING.txt', 'LICENSE')) { $null = $files.Add($file) }
    }
} finally { Pop-Location }
foreach ($file in Get-ChildItem -LiteralPath $PSScriptRoot -Recurse -File) {
    $relative = $file.FullName.Substring($root.Length).TrimStart('\', '/').Replace('\', '/')
    if ($relative -match '/(__pycache__|\.desktop-runtime)/' -or $file.Extension -eq '.pyc') { continue }
    $null = $files.Add($relative)
}
foreach ($relative in $files) {
    # Application scripts live inside the executable. Developer copies go in Source.zip.
    if ($relative -match '^tools/console/' -and ($relative -match '\.(ps1|cs)$' -or $relative -match '^tools/console/tests/')) { continue }
    $destination = Join-Path $bundle "compiler/$relative"
    $null = New-Item -ItemType Directory -Path (Split-Path -Parent $destination) -Force
    Copy-Item -LiteralPath (Join-Path $root $relative) -Destination $destination
}
$sourceZip = [IO.Compression.ZipFile]::Open((Join-Path $bundle 'Source.zip'), [IO.Compression.ZipArchiveMode]::Create)
try {
    foreach ($relative in $files) {
        $null = [IO.Compression.ZipFileExtensions]::CreateEntryFromFile($sourceZip, (Join-Path $root $relative), $relative)
    }
    foreach ($relative in @('README.md', 'build-console.ps1', 'Open Super Flippin Duper QB64.cmd')) {
        $null = [IO.Compression.ZipFileExtensions]::CreateEntryFromFile($sourceZip, (Join-Path $root $relative), $relative)
    }
} finally { $sourceZip.Dispose() }
@'
Super Flippin Duper QB64

1. Extract the entire ZIP into a folder you can write to.
2. Double-click SuperFlippinDuperQB64.exe.
3. Open a .bas file (or choose a demo) and select GSG, iiRcade or Chromecast with Google TV.
   Controls and compatibility are analyzed automatically; setup locks briefly with a clear
   progress message. Review red WARNING entries in the log for file/line details
   and suggested fixes. Compatibility warnings do not block compilation.
4. Game name sets the GSG executable filename or Android launcher label.
5. The assets folder beside the BASIC file is packaged automatically. Use Game files >
   Choose folder for a different location. Check dependencies is an optional report
   of referenced music, images, fonts, data files, includes and path warnings.
6. For GSG choose Save game ZIP, Install on SD card, or Share game installer ZIP.
   Use Choose SD card for a direct install, or Save as for a ZIP. Android targets
   save an APK with Save as. Chromecast also offers Install and run on Chromecast:
   enter its paired Wireless debugging IP:port, then Compile + run on TV.
7. GSG menu images lets you choose optional game and SFDQB64 artwork.
   Every slot shows the exact size and format. Click a preview to replace it.
8. Share compiler creates a complete Windows app ZIP for another developer.
9. Controls > Configure controls maps buttons to the keys your BASIC game uses.
   New games receive suggested controls. Saved mappings are preserved. The
   Analysis tab shows source evidence, unassigned inputs and review notes.
   Use suggested controls replaces keys while preserving lights and auto firing; Save accepts it.
   Reanalyze rereads edited source/includes for control and compatibility suggestions.
   Play-test the suggested layout and menu controls.
   Choose a preset or individual keys, Save controls, then Compile. Settings are
   remembered per source and target and included in the game. GSG includes all
   game buttons, keypad, trackball and spinner. Home defaults to Exit game.
   The GSG firmware enables either keypad or spinner; trackball works with both.
   Select the active mode in the Trackball / spinner tab. Letters are case-sensitive.
   Smart Lights defaults to Automatic (follow assigned controls). Choose On/Off
   per light if desired; settings are saved per game. The trackball stays lit
   while its input is enabled. Save, compile and install to apply light changes.
   D-Pad auto firing defaults to OFF. For games needing repeated taps, turn it ON
   and set Fires per second (1-60, initially 20). Simulated taps supports adjustable
   press duration; Key repeat keeps the key held. Repeat delay sets the wait before
   the first repeat. Settings stay with this game and target. Save, compile and install.
   Compile and install the new game after changing controls. Check title/menu keys.
10. GSG music uses automatic streaming for large/long tracks, including MP3.
    Short effects stay buffered. Stop old looping tracks before closing them
    when changing levels. See compiler/tools/console/README.md for sample-access
    compatibility and detailed control/audio behavior.

Direct installs need a prepared community-firmware card containing Games, bin,
and start_local_sd.sh with custom-hook support. Blank cards are not formatted.
Changed originals are backed up under SFDQB64 Backups. Keep the card connected
until success, then safely eject it and restart the handheld's community menu.
Game installer ZIPs include Install game.exe: recipients need no WSL or compiler.
System artwork uses the GSG theme; game artwork uses standard menu canvases.
Hover over controls for help. Images are never silently resized or converted.

For a first test, choose WAV Raiders and GameStation Go, choose an output ZIP
with Save as, then Compile. The app prepares artwork and sound.
The progress bar reports the current stage; Open package folder shows your result.
How to test explains the console installation and controls.
Build logs are in compiler\.build\desktop\runs inside dated run folders.
Each log filename includes the game name, target and unique run identifier.
Log entries show local time with UTC offset and elapsed seconds since build start.

Keep the compiler folder beside the EXE. No PowerShell scripts need to be opened
or run manually. Source.zip contains the corresponding developer source code.

Requires x86-64 Windows 10 build 19041 or newer, Internet and hardware virtualization.
Compile automatically installs WSL, a dedicated Debian 12 environment and the
selected target's build tools. Accept Windows administrator approval if requested.
If Windows needs a restart, restart, reopen this app and Compile again.
No separate Debian download, Linux username/password or Windows Python is needed.
Build options > Prepare tools can do setup before you choose a game.
GSG Zig is included. Android tools download for iiRcade and Chromecast.
Downloads use up to eight segments and known responding mirrors with checksum
verification. Servers without byte-range support use verified full transfers.
APT handles signed repository metadata through its own transport.
Existing WSL distributions and your default distribution are preserved.

Headless automation (first setup can request Windows administrator approval):
  SuperFlippinDuperQB64.exe --headless --demo wav-raiders --target go --output "WAV Raiders.zip"
  SuperFlippinDuperQB64.exe --headless --source "game.bas" --target iircade --output "game.apk"
  SuperFlippinDuperQB64.exe --headless --demo wav-raiders --target chromecast --output "TV Game.apk"
  SuperFlippinDuperQB64.exe --share-compiler --output "Compiler.zip"
  SuperFlippinDuperQB64.exe --prepare-tools --target go
  SuperFlippinDuperQB64.exe --self-test

Use --help for options. Automation should wait for the process and check its
exit code (0 is success, 3010 means restart and rerun); stdout/stderr contain progress and errors.
In interactive PowerShell, append | Out-Host to wait for this GUI-subsystem EXE.

See compiler/LICENSE, compiler/licenses and the demo folders for license terms.
This is a portable preview build. Physical console play testing is separate
from successful compilation.
'@ | Set-Content -LiteralPath (Join-Path $bundle 'START HERE.txt') -Encoding UTF8
$dist = Join-Path $root 'dist'
$null = New-Item -ItemType Directory -Path $dist -Force
$zip = Join-Path $work 'SuperFlippinDuperQB64-Windows.zip'
$archive = [IO.Compression.ZipFile]::Open($zip, [IO.Compression.ZipArchiveMode]::Create)
$inventory = @(Get-ChildItem -LiteralPath $bundle -Recurse -File | ForEach-Object { $_.FullName.Substring($bundle.Length).TrimStart('\','/').Replace('\','/') })
$inventory | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $bundle 'distribution-files.json') -Encoding UTF8
try {
    foreach ($file in Get-ChildItem -LiteralPath $bundle -Recurse -File) {
        $relative = $file.FullName.Substring($bundle.Length).TrimStart('\', '/').Replace('\', '/')
        $null = [IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive, $file.FullName, ('Super Flippin Duper QB64/' + $relative), [IO.Compression.CompressionLevel]::Optimal)
    }
} finally { $archive.Dispose() }
$destinationZip = Join-Path $dist 'SuperFlippinDuperQB64-Windows.zip'
Copy-Item -LiteralPath $zip -Destination $destinationZip -Force
$checksum=(Get-FileHash -LiteralPath $destinationZip -Algorithm SHA256).Hash.ToLowerInvariant() + '  SuperFlippinDuperQB64-Windows.zip' + "`n"
[IO.File]::WriteAllText(($destinationZip+'.sha256'),$checksum,[Text.Encoding]::ASCII)
Write-Output "Executable: $OutputExe"
Write-Output "Shareable ZIP: $destinationZip"
Write-Output "Staged package: $bundle"
