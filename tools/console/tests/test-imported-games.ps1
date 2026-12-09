param(
    [string]$Exe = (Join-Path $PSScriptRoot '../../../SuperFlippinDuperQB64.exe'),
    [string]$OutputDirectory = (Join-Path $PSScriptRoot '../../../.build/imported-games/packages'),
    [ValidateSet('go','iircade')][string]$Target = 'go',
    [ValidateSet('snake', 'nishikihebi', 'box-zombies', 'galactic-defender', 'lineup-minesweeper', 'desert-rally')][string]$Only
)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression.FileSystem
$Exe = [IO.Path]::GetFullPath($Exe)
$OutputDirectory = [IO.Path]::GetFullPath($OutputDirectory)
$null = New-Item -ItemType Directory -Force -Path $OutputDirectory
$games = Get-Content (Join-Path $PSScriptRoot '../demos/imported-games.json') -Raw | ConvertFrom-Json
foreach ($game in $games) {
    if ($Only -and $Only -ne $game.id) { continue }
    $extension = if ($Target -eq 'go') { 'zip' } else { 'apk' }
    $output = Join-Path $OutputDirectory "$($game.id).$extension"
    $arguments = '--headless --demo ' + $game.id + ' --target ' + $Target + ' --name ' + $game.id + ' --output "' + $output + '" --overwrite --no-setup'
    $start = [Diagnostics.ProcessStartInfo]::new($Exe, $arguments)
    $start.UseShellExecute = $false; $start.CreateNoWindow = $true
    $start.RedirectStandardOutput = $true; $start.RedirectStandardError = $true
    Write-Output "Compiling $($game.title) through the app ($Target)..."
    $process = [Diagnostics.Process]::Start($start)
    try {
        $stdout = $process.StandardOutput.ReadToEndAsync()
        $stderr = $process.StandardError.ReadToEndAsync()
        while (-not $process.WaitForExit(10000)) { Write-Output "$($game.title): app build still running..." }
        $log = $stdout.Result + $stderr.Result
        [IO.File]::WriteAllText((Join-Path $OutputDirectory "$($game.id)-$Target.log"), $log)
        if ($process.ExitCode -ne 0) { throw "$($game.title) build failed:`n$log" }
    } finally { $process.Dispose() }
    $zip = [IO.Compression.ZipFile]::OpenRead($output)
    try {
        $names = @($zip.Entries | ForEach-Object { $_.FullName })
        $assetPrefix = if ($Target -eq 'go') { 'assets/' } else { 'assets/game/' }
        if (($assetPrefix + 'LICENSE') -notin $names) { throw "$($game.id): game license missing from package" }
        foreach ($asset in $game.asset_sha256.PSObject.Properties) {
            $entry = $zip.GetEntry($assetPrefix + $asset.Name)
            if (-not $entry) { throw "$($game.id): missing asset $($asset.Name)" }
            $stream = $entry.Open()
            $sha = [Security.Cryptography.SHA256]::Create()
            try { $hash = [BitConverter]::ToString($sha.ComputeHash($stream)).Replace('-','').ToLowerInvariant() }
            finally { $sha.Dispose(); $stream.Dispose() }
            if ($hash -ne $asset.Value) { throw "$($game.id): asset hash mismatch for $($asset.Name)" }
        }
        if ($Target -eq 'go') {
            if ($game.id -notin $names -or 'launch.sh' -notin $names) { throw 'Missing GSG executable or launcher' }
            $stream = $zip.GetEntry($game.id).Open()
            try {
                $header = New-Object byte[] 20
                $null = $stream.Read($header, 0, $header.Length)
                if ($header[0] -ne 127 -or $header[1] -ne 69 -or $header[4] -ne 1 -or $header[18] -ne 40) { throw 'Expected ELF32 ARM game' }
            } finally { $stream.Dispose() }
        } elseif ('lib/armeabi-v7a/libmain.so' -notin $names -or 'lib/arm64-v8a/libmain.so' -notin $names) {
            throw 'Expected both iiRcade native ABIs'
        }
        if ($game.id -eq 'box-zombies' -and ($assetPrefix + 'box-zombies.bas') -notin $names) { throw 'GPL game source missing' }
        if (@($names | Where-Object { $_ -match '(qa-mode|(-ok)|data)\.txt$' }).Count) { throw 'Test state leaked into playable package' }
    } finally { $zip.Dispose() }
    Write-Output "$($game.title): package and license checks passed."
}
Write-Output "Selected imported games compiled and packaged: $OutputDirectory"
