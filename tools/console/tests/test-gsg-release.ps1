param([string]$ReleaseZip=(Join-Path $PSScriptRoot '../../../dist/SuperFlippinDuperQB64-Windows.zip'))
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem
$root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../..'))
$work=Join-Path $root ('.build/gsg-release-tests/' + [Guid]::NewGuid().ToString('N'))
$null=[IO.Directory]::CreateDirectory($work)
[IO.Compression.ZipFile]::ExtractToDirectory([IO.Path]::GetFullPath($ReleaseZip),$work)
$app=Join-Path $work 'Super Flippin Duper QB64'
$exe=Join-Path $app 'SuperFlippinDuperQB64.exe'
$start=[Diagnostics.ProcessStartInfo]::new($exe,'--self-test'); $start.UseShellExecute=$false; $start.CreateNoWindow=$true; $start.RedirectStandardOutput=$true; $start.RedirectStandardError=$true
$p=[Diagnostics.Process]::Start($start)
try {
    $stdout=$p.StandardOutput.ReadToEndAsync(); $stderr=$p.StandardError.ReadToEndAsync()
    if (-not $p.WaitForExit(30000) -or $p.ExitCode -ne 0 -or $stdout.Result -notmatch 'UI checks passed') { throw "Extracted app failed: $($stdout.Result) $($stderr.Result)" }
} finally { $p.Dispose() }
$env:SFD_QB64_EXE=$exe; $env:SFD_QB64_ROOT=Join-Path $app 'compiler'
$runtime=Get-ChildItem -LiteralPath (Join-Path $app 'compiler/.build/desktop/runtime') -Directory | Select-Object -First 1
. (Join-Path $runtime.FullName 'desktop-common.ps1')
. (Join-Path $runtime.FullName 'gsg-distribution.ps1')
Write-GsgUtf8 (Join-Path $app 'private-game.bas') 'Private source: must never be shared.'
Write-GsgUtf8 (Join-Path $app 'compiler/.build/private.log') 'Private log: must never be shared.'
$reshared=Join-Path $work 'reshared.zip'
$start=[Diagnostics.ProcessStartInfo]::new($exe,('--share-compiler --output "' + $reshared + '"')); $start.UseShellExecute=$false; $start.CreateNoWindow=$true; $start.RedirectStandardOutput=$true; $start.RedirectStandardError=$true
$p=[Diagnostics.Process]::Start($start)
try {
    $stdout=$p.StandardOutput.ReadToEndAsync(); $stderr=$p.StandardError.ReadToEndAsync()
    if (-not $p.WaitForExit(60000)) { $p.Kill(); throw 'Headless compiler sharing timed out.' }
    if ($p.ExitCode -ne 0 -or $stdout.Result -notmatch 'Ready:') { throw "Headless compiler sharing failed: $($stdout.Result) $($stderr.Result)" }
} finally { $p.Dispose() }
$original=[IO.Compression.ZipFile]::OpenRead([IO.Path]::GetFullPath($ReleaseZip))
$copy=[IO.Compression.ZipFile]::OpenRead($reshared)
try {
    $expected=@($original.Entries | ForEach-Object FullName | Sort-Object)
    $actual=@($copy.Entries | ForEach-Object FullName | Sort-Object)
    if (Compare-Object $expected $actual) { throw 'Resharing added or removed release files.' }
    if (@($actual | Where-Object { $_ -match '/(\.build|\.git|output)/|private-game|private\.log|\.keystore$' }).Count) { throw 'Sharing leaked personal/generated content.' }
    foreach ($entry in $original.Entries) {
        $other=$copy.GetEntry($entry.FullName)
        $sha=[Security.Cryptography.SHA256]::Create(); $a=$entry.Open(); $b=$other.Open()
        try {
            $hashA=[BitConverter]::ToString($sha.ComputeHash($a)); $hashB=[BitConverter]::ToString($sha.ComputeHash($b))
            if ($hashA -ne $hashB) { throw "Sharing changed $($entry.FullName)" }
        } finally { $a.Dispose(); $b.Dispose(); $sha.Dispose() }
    }
} finally { $original.Dispose(); $copy.Dispose() }
$sources=[IO.Compression.ZipFile]::OpenRead((Join-Path $app 'Source.zip'))
try {
    foreach ($name in @('gsg-tools.ps1','gsg-desktop.ps1','gsg-distribution.ps1','gsg-install.ps1','desktop.ps1','desktop-headless.ps1','desktop-worker.ps1','desktop-host.cs')) {
        $entry=$sources.GetEntry("tools/console/$name")
        if (-not $entry) { throw "Source.zip is missing $name" }
        $reader=[IO.StreamReader]::new($entry.Open())
        try { if ($reader.ReadToEnd() -ne [IO.File]::ReadAllText((Join-Path $root "tools/console/$name"))) { throw "Source.zip is stale: $name" } }
        finally { $reader.Dispose() }
    }
} finally { $sources.Dispose() }
Write-Output "Release checks passed: extracted EXE, embedded UI and artwork dialog, complete corresponding source, headless compiler resharing without WSL, identical files/hashes, and private-file exclusion. Fixtures: $work"
