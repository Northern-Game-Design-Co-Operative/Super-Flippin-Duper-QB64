param([string]$Exe = (Join-Path $PSScriptRoot '../../../SuperFlippinDuperQB64.exe'))
$ErrorActionPreference = 'Stop'
$Exe = [IO.Path]::GetFullPath($Exe)
function Assert-Run([string]$Arguments, [int]$ExpectedCode, [string]$ExpectedText, [string]$Program = $Exe) {
    $start = New-Object Diagnostics.ProcessStartInfo
    $start.FileName = $Program
    $start.Arguments = $Arguments
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    $process = [Diagnostics.Process]::Start($start)
    try {
        $stdout = $process.StandardOutput.ReadToEndAsync()
        $stderr = $process.StandardError.ReadToEndAsync()
        if (-not $process.WaitForExit(60000)) { $process.Kill(); throw "Headless executable timed out: $Arguments" }
        $text = $stdout.Result + $stderr.Result
        if ($process.ExitCode -ne $ExpectedCode -or $text -notmatch $ExpectedText) {
            throw "Unexpected executable result for $Arguments (exit $($process.ExitCode)):`n$text"
        }
    } finally { $process.Dispose() }
}
Assert-Run '--help' 0 'Double-click the EXE'
Assert-Run '--help' 0 'chromecast'
Assert-Run '--help' 0 '--share-compiler'
Assert-Run '--self-test' 0 'UI checks passed without displaying a window'
Assert-Run '--headless --demo not-a-demo' 1 'Unknown demo'
Assert-Run '--headless --source "C:\a folder & another\missing.bas"' 1 'main .bas'
Assert-Run '--headless --demo wav-raiders --source "C:\a folder & another\game.bas"' 1 'either -Demo or -Source'
Assert-Run '--headless --target' 1 'Missing value'
Assert-Run '--headless --unknown-option' 1 'Unknown option'
Assert-Run '--headless --demo wav-raiders --target go' 1 'output directory and filename'
Assert-Run '--headless --demo wav-raiders --target chromecast' 1 'output directory and filename'
Assert-Run '--help' 0 '--delivery device'
Assert-Run '--headless --demo smoke --target chromecast --delivery device' 1 'Choose a paired Chromecast'
Assert-Run '--headless --demo smoke --target chromecast --delivery device --device 192.0.2.1' 1 'connection port'
Assert-Run '--headless --demo smoke --target go --delivery device --device 192.0.2.1:45678' 1 'Chromecast only'
Assert-Run '--share-compiler' 1 'output ZIP'
Assert-Run '--share-compiler --demo smoke --output compiler.zip' 1 'without game/build options'
Assert-Run '-PrepareTools -Source missing.bas' 1 'Tool preparation accepts'
$temporary = Join-Path ([IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../..'))) ('.build/exe-tests/' + [Guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Path $temporary -Force
$existing = Join-Path $temporary 'existing.zip'
[IO.File]::WriteAllText($existing, 'keep this file')
Assert-Run ('--share-compiler --output "' + $existing + '"') 1 'already exists'
if ([IO.File]::ReadAllText($existing) -ne 'keep this file') { throw 'Share compiler replaced an existing file without overwrite.' }
$profile = Join-Path $temporary 'bad controls.json'
[IO.File]::WriteAllText($profile, '{"InvalidButton":"x"}')
Assert-Run ('--headless --demo smoke --controls-file "' + $profile + '"') 1 'Unknown controller button'
$source=Join-Path $temporary 'dependencies.bas'
[IO.File]::WriteAllText($source,'picture& = _LOADIMAGE("missing.png")')
$dependencies=Join-Path $temporary 'dependencies.json'
Assert-Run ('--analyze-dependencies --source "'+$source+'" --dependencies-file "'+$dependencies+'"') 0 'WARNING.*missing\.png'
$diagnostics = Get-Content -LiteralPath $dependencies -Raw | ConvertFrom-Json
if ($diagnostics.findings.Count -ne 1 -or -not $diagnostics.findings[0].warning) { throw 'Missing game file was not reported.' }
if ([IO.File]::ReadAllText($source) -ne 'picture& = _LOADIMAGE("missing.png")') { throw 'The diagnostic changed the BASIC source.' }
Assert-Run ('--headless --demo mp3-visualizer --analyze-dependencies --dependencies-file "'+$dependencies+'"') 0 'Dependency diagnostics exported'
$diagnostics = Get-Content -LiteralPath $dependencies -Raw | ConvertFrom-Json
$sounds = @($diagnostics.findings | Where-Object { $_.kind -eq 'sound' })
if ($sounds.Count -ne 2 -or @($sounds | Where-Object { $_.warning }).Count) { throw 'Could not resolve the bundled MP3 visualizer track.' }
$isolated = Join-Path $temporary 'compiler.exe'
Copy-Item -LiteralPath $Exe -Destination $isolated
Assert-Run '--headless --demo smoke' 1 'support files are missing' $isolated
Write-Output 'EXE checks passed: hidden UI lifecycle, help, argument quoting, validation, exit codes and missing support files. No windows displayed.'
