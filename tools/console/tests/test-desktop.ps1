# Run with Windows PowerShell. No Linux tools or downloads required.
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '../desktop-common.ps1')
function Assert-True($Condition, [string]$Message) {
    if (-not $Condition) { throw $Message }
}
foreach ($file in @('desktop.ps1', 'desktop-common.ps1', 'desktop-theme.ps1', 'android-device.ps1', 'desktop-worker.ps1', 'desktop-start.ps1', 'desktop-headless.ps1')) {
    $tokens = $null; $errors = $null
    $null = [Management.Automation.Language.Parser]::ParseFile((Join-Path $PSScriptRoot "../$file"), [ref]$tokens, [ref]$errors)
    Assert-True ($errors.Count -eq 0) "$file failed to parse: $errors"
}
$wav = Get-ConsoleBuildPlan -Source (Join-Path $script:ConsoleRoot 'tools/console/demos/wav-raiders/wav-raiders.bas')
Assert-True ($wav.Generator -and -not $wav.Assets) 'WAV demo must generate its own assets.'
$ants = Get-ConsoleBuildPlan -Source (Join-Path $script:ConsoleRoot 'tools/console/demos/langtons-ants/ants-console.bas') -Target iircade
Assert-True (Test-Path -LiteralPath (Join-Path $ants.Assets 'LICENSE')) 'Ants must package the license.'
Assert-True ($ants.Package.EndsWith('game.apk')) 'iiRcade must produce an APK.'
foreach ($slug in @('snake', 'nishikihebi', 'box-zombies', 'galactic-defender', 'lineup-minesweeper', 'desert-rally')) {
    foreach ($target in @('go','iircade','chromecast')) {
        $import = Get-ConsoleBuildPlan -Source (Join-Path $script:ConsoleRoot "tools/console/demos/$slug/$slug.bas") -Target $target
        Assert-True (Test-Path -LiteralPath (Join-Path $import.Assets 'LICENSE')) "$slug must automatically package its license on $target."
    }
}
$temporary = Join-Path $script:ConsoleRoot ('.build/desktop-tests/' + [Guid]::NewGuid().ToString('N'))
foreach ($slug in @('galactic-defender','lineup-minesweeper','desert-rally')) {
    foreach ($target in @('go','iircade','chromecast')) {
        $analysis = Invoke-SfdControlAnalysis (Join-Path $script:ConsoleRoot "tools/console/demos/$slug/$slug.bas") $target
        Assert-True ($analysis.Mapping.Left -eq 'left' -and $analysis.Mapping.Right -eq 'right') "$slug must suggest directional controls on $target."
        if ($slug -eq 'desert-rally') {
            Assert-True ($analysis.Mapping.A -eq 'mouse_left' -and $analysis.Mapping.B -eq 'space') 'Desert Rally must offer aimed and forward shooting.'
        } else {
            Assert-True ($analysis.Mapping.A -eq 'space') "$slug must keep its main action on A."
        }
        if ($slug -eq 'lineup-minesweeper') {
            Assert-True ($analysis.Mapping.B -eq 'lctrl' -and $analysis.Mapping.X -eq 'x' -and $analysis.Mapping.Start -eq 'return') 'Minesweeper must expose flags, chords and menus.'
        }
    }
}
$null = New-Item -ItemType Directory -Path "$temporary/one/assets", "$temporary/two" -Force
# Hold a reader open throughout appends, making the GUI/worker race deterministic.
# Windows PowerShell 5.1 Add-Content fails this case despite ReadWrite sharing.
$sharedLog = Join-Path $temporary 'shared build.log'
Add-ConsoleBuildLog -Path $sharedLog -Message 'Existing log content'
$reader = [IO.File]::Open($sharedLog, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
try {
    $unicode = 'Downloaded ' + [char]0x00e9 + '.deb'
    foreach ($index in 1..100) {
        Add-ConsoleBuildLog -Path $sharedLog -Message "$index $unicode"
        $tail = Get-Content -LiteralPath $sharedLog -Tail 1
        Assert-True ($tail -eq "$index $unicode") 'Readers must see flushed UTF-8 log lines during appends.'
    }
} finally { $reader.Dispose() }
$lines = @(Get-Content -LiteralPath $sharedLog)
Assert-True ($lines.Count -eq 101 -and $lines[0] -eq 'Existing log content') 'Appending must preserve every previous log line.'
$exclusive = [IO.File]::Open($sharedLog, [IO.FileMode]::Open, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
$exclusive.Dispose()
# Exercise the worker's actual logging function without starting WSL or a build.
$tokens = $null; $errors = $null
$workerAst = [Management.Automation.Language.Parser]::ParseFile((Join-Path $PSScriptRoot '../desktop-worker.ps1'), [ref]$tokens, [ref]$errors)
$loggingFunction = $workerAst.Find({ param($node) $node -is [Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Write-BuildLog' }, $true)
. ([scriptblock]::Create($loggingFunction.Extent.Text))
$runFolder = $temporary
$logPath = Join-Path $temporary 'timed.log'
$script:BuildClock = [Diagnostics.Stopwatch]::StartNew()
$script:Progress = $null
$Console = $false
Write-BuildLog '[20/40] Building game.o'
$timedLine = Get-Content -LiteralPath $logPath -Tail 1
$timingPattern = '^\[\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}[+-]\d{2}:\d{2} \+\d+\.\d{3}s\] '
Assert-True ($timedLine -match ($timingPattern + '\[20/40\] Building game.o$')) 'Worker output must include millisecond wall time, UTC offset and elapsed seconds.'
$timedProgress = Get-Content -LiteralPath (Join-Path $runFolder 'progress.json') -Raw | ConvertFrom-Json
Assert-True ($timedProgress.Percent -eq 50 -and $timedProgress.Stage -eq 'Compiling game') 'Timestamped logging must preserve progress snapshots.'
Write-BuildLog "ERROR: first line`r`nsecond line`nthird line"
$timedLines = @(Get-Content -LiteralPath $logPath)
Assert-True ($timedLines.Count -eq 4 -and @($timedLines | Where-Object { $_ -notmatch $timingPattern }).Count -eq 0) 'Every line of multiline diagnostics must be timestamped.'
$sample = Format-ConsoleBuildLogMessage -Message 'sample' -Elapsed ([TimeSpan]::FromMilliseconds(90061123)) -Timestamp ([DateTimeOffset]::Parse('2026-12-04T14:21:05.123-05:00'))
Assert-True ($sample -eq '[2026-12-04T14:21:05.123-05:00 +90061.123s] sample') 'Elapsed time must not wrap after a day and timestamps must preserve the UTC offset.'
Set-Content -LiteralPath "$temporary/one/game.bas" -Value 'SYSTEM'
Set-Content -LiteralPath "$temporary/two/game.bas" -Value 'SYSTEM'
$one = Get-ConsoleBuildPlan -Source "$temporary/one/game.bas"
$two = Get-ConsoleBuildPlan -Source "$temporary/two/game.bas"
Assert-True ($one.Assets -eq "$temporary/one/assets".Replace('/', '\')) 'Must detect adjacent assets.'
Assert-True ($one.Output -ne $two.Output) 'Same-named games must have different output folders.'
$android = Get-ConsoleBuildPlan -Source "$temporary/one/game.bas" -Target iircade
Assert-True ($android.Output -ne $one.Output) 'Targets must have different output folders.'
$tv = Get-ConsoleBuildPlan -Source "$temporary/one/game.bas" -Target chromecast -Name 'TV: Game & Demo' -OutputFile "$temporary/tv.apk" -RequireOutput
Assert-True ($tv.Output -ne $one.Output -and $tv.Output -ne $android.Output) 'Chromecast build output must be isolated from GSG and iiRcade.'
Assert-True ($tv.Name -eq 'TV: Game & Demo' -and $tv.Package.EndsWith('game.apk')) 'Chromecast must preserve its Android launcher label and produce an APK.'
Assert-True ((Get-ConsoleBuildPlan -Source $wav.Source -Target chromecast).Generator) 'Chromecast must generate the same demo assets.'
foreach ($delivery in @('sd','bundle')) {
    $rejected = $false
    try { $null = Get-ConsoleBuildPlan -Source $wav.Source -Target chromecast -Delivery $delivery } catch { $rejected = $_ -match 'only available for GSG' }
    Assert-True $rejected 'Chromecast must reject GSG-only delivery modes.'
}
$rejected = $false
try { $null = Get-ConsoleBuildPlan -Source $wav.Source -Target chromecast -OutputFile "$temporary/wrong.zip" } catch { $rejected = $_ -match '.apk' }
Assert-True $rejected 'Chromecast must reject a ZIP destination.'
$rejected = $false
try { Get-ConsoleBuildPlan -Source $wav.Source -RequireOutput } catch { $rejected = $true }
Assert-True $rejected 'An explicit output filename is required.'
$destination = Join-Path $temporary 'My finished game.zip'
$exportPlan = Get-ConsoleBuildPlan -Source $wav.Source -OutputFile $destination -RequireOutput
Assert-True ($exportPlan.Destination -eq $destination) 'The exact chosen filename must be retained.'
$rejected = $false
try { Get-ConsoleBuildPlan -Source $wav.Source -OutputFile (Join-Path $temporary 'wrong.apk') -RequireOutput } catch { $rejected = $true }
Assert-True $rejected 'Wrong package extension must be rejected.'
$fakePackage = Join-Path $temporary 'built.zip'
Set-Content -LiteralPath $fakePackage -Value 'new package'
Set-Content -LiteralPath $destination -Value 'previous package'
$rejected = $false
try { Export-ConsolePackage -Package $fakePackage -Destination $destination } catch { $rejected = $true }
Assert-True ($rejected -and (Get-Content -LiteralPath $destination) -eq 'previous package') 'Unapproved replacement must preserve the existing file.'
Export-ConsolePackage -Package $fakePackage -Destination $destination -Overwrite
Assert-True ((Get-Content -LiteralPath $destination) -eq 'new package') 'Approved export must replace only the chosen file.'
$progress = Get-ConsoleProgress -Line 'Downloading zig-x86_64-linux-0.15.2...'
$progress = Get-ConsoleProgress -Current $progress -Line ' 17 51.2M 17 8991k 0 0 24297 0 0:36:51 0:06:18 0:30:33 23740'
Assert-True ($progress.Percent -eq 17 -and $progress.Detail -match '0:30:33') 'Download percent and ETA must be reported.'
$progress = Get-ConsoleProgress -Line '[20/40] Building game.o'
Assert-True ($progress.Percent -eq 50) 'Compilation progress must use actual completed steps.'
$progress = Get-ConsoleProgress -Line 'Building the Linux QB64 compiler...'
Assert-True ($null -eq $progress.Percent) 'Unknown-duration compiler setup must be indeterminate.'
$progress = Get-ConsoleProgress -Line 'QB64_DOWNLOAD: 73 39321600 53733924'
Assert-True ($progress.Percent -eq 73) 'Parallel download progress must be recognized.'
$progress = Get-ConsoleProgress -Line 'QB64_PROGRESS: 75% | Building QB64 (first build) | 3/4 steps complete; Linking; 15s in this step'
Assert-True ($progress.Percent -eq 75 -and $progress.Stage -eq 'Building QB64 (first build)' -and $progress.Detail -match '15s in this step') 'Compiler heartbeat must retain measured progress and detail.'
$progress = Get-ConsoleProgress -Line 'QB64_PROGRESS: 42% | Unpacking tools (first use) | 42/100 archive entries processed; 10s elapsed'
Assert-True ($progress.Percent -eq 42 -and $progress.Stage -eq 'Unpacking tools (first use)') 'Unpacking progress must reach the GUI.'
$override = Get-ConsoleBuildPlan -Source $wav.Source -Assets "$temporary/one/assets"
Assert-True ($override.Assets -and -not $override.Generator) 'Explicit assets must take priority over demo generation.'
$rejected = $false
try { Get-ConsoleBuildPlan -Source "$temporary/missing.bas" } catch { $rejected = $true }
Assert-True $rejected 'Missing source must be rejected.'
$rejected = $false
try { Get-ConsoleBuildPlan -Source $wav.Source -Assets "$temporary/missing" } catch { $rejected = $true }
Assert-True $rejected 'Missing explicit assets must be rejected.'
$request = Join-Path $temporary 'request.json'
@{ Source = "$temporary/missing.bas"; Target = 'go'; Assets = ''; Distro = '' } |
    ConvertTo-Json | Set-Content -LiteralPath $request -Encoding UTF8
$workerLog = Get-ConsoleBuildLogPath -RunFolder $temporary -Source "$temporary/missing.bas" -Target go
[IO.File]::WriteAllText($workerLog, '')
$reader = [IO.File]::Open($workerLog, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
try {
    $workerConsole = & "$env:SystemRoot/System32/WindowsPowerShell/v1.0/powershell.exe" -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot '../desktop-worker.ps1') -Request $request -Console
} finally { $reader.Dispose() }
Assert-True ($LASTEXITCODE -eq 1) 'Invalid build must exit unsuccessfully.'
$result = Get-Content -LiteralPath (Join-Path $temporary 'result.json') -Raw | ConvertFrom-Json
Assert-True (-not $result.Success -and $result.Error -match 'main .bas') 'Worker must return an actionable error to the app.'
Assert-True ((Get-Content -LiteralPath $workerLog -Raw) -match ($timingPattern + 'ERROR:')) 'Worker must retain its timestamped, game-named error log.'
Assert-True ($workerConsole -eq (Get-Content -LiteralPath $workerLog)) 'Terminal output must match the timestamped saved entry.'
$namedLog = Get-ConsoleBuildLogPath -RunFolder 'C:\runs\20261204-120000-12345678' -Source 'D:\Games\MazeLabRedux.BAS' -Target go
Assert-True ($namedLog -eq 'C:\runs\20261204-120000-12345678\MazeLabRedux-go-20261204-120000-12345678.log') 'Log filenames must identify the game, target and unique run.'
$namedLog = Get-ConsoleBuildLogPath -RunFolder $temporary -Source 'C:\Games\My Game [demo].bas' -Target iircade
Assert-True ((Split-Path -Leaf $namedLog) -like 'My-Game--demo-iircade-*.log') 'Game names must be safe for log filenames.'
$namedLog = Get-ConsoleBuildLogPath -RunFolder $temporary -PrepareTools -Target go
Assert-True ((Split-Path -Leaf $namedLog) -like 'prepare-tools-go-*.log') 'Tool preparation must have an identifiable log without a game source.'
$freshTools = Join-Path $temporary 'fresh checkout/tools/console'
$null = New-Item -ItemType Directory -Path $freshTools -Force
foreach ($name in @('controller-mapping.ps1', 'controller-mapping.json', 'control-analysis.cs', 'dependency-analysis.cs', 'dependencies.ps1', 'dependencies-desktop.ps1', 'control-analysis.ps1', 'control-analysis-worker.ps1', 'control-analysis-desktop.ps1', 'desktop-start.ps1', 'desktop-host.cs', 'package-desktop.ps1', 'desktop.ps1', 'desktop-common.ps1', 'desktop-theme.ps1', 'android-device.ps1', 'desktop-headless.ps1', 'desktop-worker.ps1', 'windows-bootstrap.ps1', 'segmented-download.cs', 'gsg-tools.ps1', 'gsg-desktop.ps1', 'gsg-distribution.ps1', 'gsg-install.ps1', 'go-menu.sh')) {
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot "../$name") -Destination $freshTools
}
$freshHost = & "$env:SystemRoot/System32/WindowsPowerShell/v1.0/powershell.exe" -NoProfile -ExecutionPolicy Bypass -File (Join-Path $freshTools 'desktop-start.ps1') -PrepareOnly
Assert-True ($LASTEXITCODE -eq 0 -and (Test-Path -LiteralPath $freshHost -PathType Leaf)) 'First launch must build its native host in a fresh checkout.'
$launcher = Join-Path $script:ConsoleRoot 'Open Super Flippin Duper QB64.cmd'
$helpOutput = & $launcher -Headless -Help
Assert-True ($LASTEXITCODE -eq 0 -and ($helpOutput -join "`n") -match 'headless compiler') 'Root launcher must expose headless help and preserve success exit status.'
$ErrorActionPreference = 'Continue'
$badOutput = & $launcher -Headless -Demo not-a-demo 2>&1
$badCode = $LASTEXITCODE
$ErrorActionPreference = 'Stop'
Assert-True ($badCode -ne 0 -and ($badOutput -join "`n") -match 'Unknown demo') 'Headless errors must go to the terminal with a failure exit code.'
$ErrorActionPreference = 'Continue'
$badOutput = & $launcher -Headless -Source "$temporary/missing.bas" 2>&1
$badCode = $LASTEXITCODE
$ErrorActionPreference = 'Stop'
Assert-True ($badCode -ne 0 -and ($badOutput -join "`n") -match 'main .bas') 'Missing headless source must fail without a file picker.'
Write-Output 'Desktop/headless checks passed: timestamps and elapsed time, multiline errors, unchanged progress, matching terminal logs, shared log readers, UTF-8 appends, syntax, demos, assets, output isolation, worker errors, first-launch compilation, headless help and CLI exit codes.'
