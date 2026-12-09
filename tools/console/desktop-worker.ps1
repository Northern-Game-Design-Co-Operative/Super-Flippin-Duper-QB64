param([Parameter(Mandatory = $true)][string]$Request, [switch]$Console)
$ErrorActionPreference = 'Stop'
$script:BuildClock = [Diagnostics.Stopwatch]::StartNew()
. (Join-Path $PSScriptRoot 'desktop-common.ps1')
. (Join-Path $PSScriptRoot 'windows-bootstrap.ps1')
. (Join-Path $PSScriptRoot 'gsg-distribution.ps1')
$runFolder = Split-Path -Parent ([IO.Path]::GetFullPath($Request))
$logPath = Join-Path $runFolder 'build.log'
$resultPath = Join-Path $runFolder 'result.json'
$script:WslOptions = @()
$script:WslEnvironment = @()
$script:Progress = $null
$script:SoundWarnings = 0
$buildLock = $null
$hasBuildLock = $false

function Write-BuildLog([string]$Message) {
    if ($Message -match '^Sound file (not found|needs a path)') { $script:SoundWarnings++ }
    $entry = Format-ConsoleBuildLogMessage -Message $Message -Elapsed $script:BuildClock.Elapsed
    Add-ConsoleBuildLog -Path $logPath -Message $entry
    if ($Console) { [Console]::WriteLine($entry) }
    # Parse the original message so timestamps never affect progress detection.
    $next = Get-ConsoleProgress -Line $Message -Current $script:Progress
    if ($next) {
        $script:Progress = $next
        $progressPath = Join-Path $runFolder 'progress.json'
        $temporary = $progressPath + '.tmp'
        try {
            [IO.File]::WriteAllText($temporary, ($next | ConvertTo-Json), [Text.UTF8Encoding]::new($false))
            if ([IO.File]::Exists($progressPath)) { [IO.File]::Replace($temporary, $progressPath, [NullString]::Value) }
            else { [IO.File]::Move($temporary, $progressPath) }
        } catch { } # A progress-reader race must not fail a compilation.
    }
}

function Invoke-BuildWsl {
    param([string[]]$Command, [switch]$AsRoot, [switch]$Capture, [switch]$AllowFailure)
    $options = @($script:WslOptions)
    if ($AsRoot -and $options -notcontains '--user') { $options += @('--user', 'root') }
    if ($script:WslEnvironment.Count) { $Command = @('env') + $script:WslEnvironment + $Command }
    $options += @('--exec') + $Command
    # PowerShell 5.1 wraps native stderr as ErrorRecord, including ordinary compiler warnings.
    $ErrorActionPreference = 'Continue'
    $lines = [Collections.Generic.List[string]]::new()
    & wsl.exe @options 2>&1 | ForEach-Object {
        # WSL's own startup errors can arrive as UTF-16 bytes through native pipes.
        $line = $_.ToString() -replace '\x00', ''
        if ($Capture) { $lines.Add($line) } else { Write-BuildLog $line }
    }
    $code = $LASTEXITCODE
    $ErrorActionPreference = 'Stop'
    if ($code -ne 0 -and -not $AllowFailure) {
        if ($Capture) { Write-BuildLog ($lines -join "`n") }
        throw "Build step failed (exit $code). See the build details below."
    }
    if ($Capture) { return ($lines -join "`n").Trim() }
    return $code
}

function Convert-BuildPath([string]$Path) {
    Invoke-BuildWsl -Command @('wslpath', '-a', $Path) -Capture
}

try {
    $requestData = Get-Content -LiteralPath $Request -Raw | ConvertFrom-Json
    $logPath = Get-ConsoleBuildLogPath -RunFolder $runFolder -Source $requestData.Source -Target $requestData.Target -PrepareTools:([bool]$requestData.PrepareTools)
    if ($requestData.Action -eq 'ShareCompiler') {
        Write-BuildLog 'QB64_STAGE: Creating compiler sharing ZIP'
        Export-SfdCompilerBundle -Destination $requestData.OutputFile -Overwrite:([bool]$requestData.Overwrite) | ForEach-Object { Write-BuildLog "$_" }
        @{ Success=$true; Package=$requestData.OutputFile; Output=(Split-Path -Parent $requestData.OutputFile) } | ConvertTo-Json | Set-Content -LiteralPath $resultPath -Encoding UTF8
        Write-BuildLog "Ready: $($requestData.OutputFile)"
        exit 0
    }
    if ($requestData.PrepareTools) {
        if ($requestData.Target -notin @('go', 'iircade', 'chromecast')) { throw 'Choose go, iircade or chromecast as the tools target.' }
        $plan = [pscustomobject]@{ Target = $requestData.Target }
    } else {
        $delivery = if ($requestData.Delivery) { $requestData.Delivery } else { 'package' }
        $plan = Get-ConsoleBuildPlan -Source $requestData.Source -Target $requestData.Target -Assets $requestData.Assets -Name $requestData.Name -OutputFile $requestData.OutputFile -RequireOutput -Overwrite:([bool]$requestData.Overwrite) -Delivery $delivery -SdCard $requestData.SdCard -Artwork $requestData.Artwork -Controls $requestData.Controls -Device $requestData.Device
        # Keep the intermediate package bound to this request through export.
        $buildLock = [Threading.Mutex]::new($false, "Local\SFD-QB64-Build-$($plan.BuildKey)")
        try { $hasBuildLock = $buildLock.WaitOne(0) } catch [Threading.AbandonedMutexException] { $hasBuildLock = $true }
        if (-not $hasBuildLock) { throw 'This source is already building for the selected target.' }
        # Recheck the current source for the dated log, including manual/headless builds.
        try {
            $audit=Invoke-SfdControlAnalysis $plan.Source $plan.Target
            Write-BuildLog (Get-SfdCompatibilityText $audit)
        } catch { Write-BuildLog ('WARNING [AUDIT-INCOMPLETE]: '+$_.Exception.Message+' Compilation will still be attempted.') }
    }
    if ($delivery -eq 'device') {
        Write-BuildLog 'QB64_STAGE: Checking Chromecast connection'
        $connected = Connect-SfdChromecast $plan.Device
        Write-BuildLog "Selected $($connected.Model) at $($plan.Device)."
    }
    Write-BuildLog 'Checking the build environment...'
    $setupLock = [Threading.Mutex]::new($false, 'Local\SFD-QB64-Setup')
    $hasSetupLock = $false
    try {
        try { $hasSetupLock = $setupLock.WaitOne(0) } catch [Threading.AbandonedMutexException] { $hasSetupLock = $true }
        if (-not $hasSetupLock) { throw 'Another QB64 setup is running. Wait for it to finish, then try again.' }
        $selectedDistro = Ensure-BuildDistro ([string]$requestData.Distro) (-not ($requestData.Check -or $requestData.NoSetup))
        $script:WslOptions = @('--distribution', $selectedDistro)
        if ($selectedDistro -eq $script:ManagedDistro) {
            # Keep toolchains on Linux's native filesystem, shared across extracted
            # app versions, and isolated from another distro's checkout symlinks.
            $script:WslEnvironment = @('QB64_CONSOLE_TOOLCHAINS=/root/.cache/sfd-qb64/toolchains')
            $script:WslOptions += @('--user', 'root')
        }
        $architecture = Invoke-BuildWsl -Command @('uname', '-m') -Capture
        if ($architecture -ne 'x86_64') { throw 'This compiler currently requires x86-64 Windows and a Debian-based WSL distribution.' }
        if ($selectedDistro -eq $script:ManagedDistro) {
            $release = Invoke-BuildWsl -Command @('cat', '/etc/os-release') -Capture
            if ($release -notmatch '(?m)^VERSION_ID="?12"?\s*$' -or $release -notmatch '(?m)^ID="?debian"?\s*$') {
                throw 'The SFD-QB64-Debian12 name is already registered to a different Linux version. Select your Debian 12 distribution in Build options.'
            }
        }
        $null = Invoke-BuildWsl -Command @('sh', '-c', 'command -v apt-get') -Capture
        $linuxRoot = Convert-BuildPath $script:ConsoleRoot
        $builder = "$linuxRoot/tools/console/build.sh"
        $code = Invoke-BuildWsl -Command @('bash', $builder, 'doctor', $plan.Target) -AllowFailure
        if ($code -ne 0) {
            if ($requestData.Check -or $requestData.NoSetup) {
                throw 'Build prerequisites are missing or misconfigured. See doctor output above; run setup or build without -NoSetup to install missing Linux packages.'
            }
            Write-BuildLog 'Preparing Linux build tools for the first build. This may take several minutes...'
            Install-DebianDownloadBootstrap
            $null = Invoke-BuildWsl -AsRoot -Command @('env', 'DEBIAN_FRONTEND=noninteractive', 'bash', $builder, 'setup', $plan.Target)
            $null = Invoke-BuildWsl -Command @('bash', $builder, 'doctor', $plan.Target)
        }
        } finally {
        if ($hasSetupLock) { $setupLock.ReleaseMutex() }
        $setupLock.Dispose()
    }
    if ($requestData.PrepareTools) {
        $null = Invoke-BuildWsl -Command @('bash', $builder, 'tools', $plan.Target)
        @{ Success = $true; PrepareTools = $true; Target = $plan.Target } | ConvertTo-Json | Set-Content -LiteralPath $resultPath -Encoding UTF8
        Write-BuildLog 'Build tools are ready. No game was compiled.'
        exit 0
    }
    $assets = $plan.Assets
    if ($plan.Generator -and -not $requestData.Check) {
        Write-BuildLog 'Preparing demo artwork and sound...'
        $assets = Join-Path $runFolder 'assets'
        $null = Invoke-BuildWsl -Command @('python3', (Convert-BuildPath $plan.Generator), (Convert-BuildPath $assets))
    }
    if ($requestData.Check) { Write-BuildLog 'Checking source, output and installed tools without compiling...' }
    else { Write-BuildLog 'Compiling your game. First use prepares the tools and builds QB64; later builds reuse them.' }
    $command = @('bash', $builder, $plan.Target, (Convert-BuildPath $plan.Source), '--output', (Convert-BuildPath $plan.Output))
    $controlsPath = Join-Path $runFolder 'controller-mapping.json'
    Save-SfdControllerMapping $controlsPath $plan.Controls
    $command += @('--controls-file', (Convert-BuildPath $controlsPath))
    if ($requestData.Jobs) { $command += @('--jobs', [string]$requestData.Jobs) }
    if ($requestData.NoBuildCache) { $command += '--no-build-cache' }
    Write-BuildLog ('Controller mapping: ' + (Get-SfdControllerSummary $plan.Controls))
    if ($plan.Target -eq 'go' -or $requestData.Name) { $command += "--name=$($plan.Name)" }
    if ($assets) { $command += @('--assets', (Convert-BuildPath $assets)) }
    if ($requestData.Check) { $command += '--check' }
    # Match the command-line wrapper's existing Android SDK discovery.
    if ($plan.Target -in @('iircade', 'chromecast') -and $env:LOCALAPPDATA) {
        $jar = Join-Path $env:LOCALAPPDATA 'Android/Sdk/platforms/android-34/android.jar'
        if (Test-Path -LiteralPath $jar -PathType Leaf) {
            $command = @('env', "QB64_ANDROID_JAR=$(Convert-BuildPath $jar)") + $command
        }
    }
    $null = Invoke-BuildWsl -Command $command
    if ($requestData.Check) {
        @{ Success = $true; Check = $true; Target = $plan.Target } | ConvertTo-Json | Set-Content -LiteralPath $resultPath -Encoding UTF8
        Write-BuildLog 'Checks passed. No compilation, setup or downloads were performed.'
        exit 0
    }
    if (-not (Test-Path -LiteralPath $plan.Package -PathType Leaf)) { throw 'The build ended without producing a package.' }
    $backup = $null
    if ($plan.Target -eq 'go') {
        $plan.Package = Add-GsgPackageArtwork -Package $plan.Package -Artwork $requestData.Artwork -Folder $runFolder
    }
    if ($delivery -eq 'sd') {
        Write-BuildLog 'QB64_STAGE: Installing and verifying SD-card files'
        $installed=Install-GsgPackage -Package $plan.Package -Card $plan.SdCard -Artwork $requestData.Artwork -Replace:([bool]$requestData.Overwrite) -Progress { param($percent,$stage) Write-BuildLog "QB64_PROGRESS: $percent% | $stage | Keep the card connected" }
        $backup=$installed.Backup
        Write-BuildLog "Installed $($installed.Game). Backup: $backup. Safely eject the card before removing it."
    } elseif ($delivery -eq 'device') {
        if ($plan.Destination -ne $plan.Package) { Export-ConsolePackage -Package $plan.Package -Destination $plan.Destination -Overwrite:([bool]$requestData.Overwrite) }
        Write-BuildLog "APK retained at $($plan.Destination)"
        Write-BuildLog 'QB64_STAGE: Installing and launching on Chromecast'
        $deployed = Install-SfdChromecast -Package $plan.Destination -Metadata (Join-Path $plan.Output 'android-build.json') -Device $plan.Device -Log { param($message) Write-BuildLog $message }
    } elseif ($delivery -eq 'bundle') {
        Write-BuildLog 'QB64_STAGE: Creating game installer ZIP'
        New-GsgGameBundle -Package $plan.Package -Artwork $requestData.Artwork -Destination $plan.Destination -Executable $env:SFD_QB64_EXE -Overwrite:([bool]$requestData.Overwrite)
    } else {
        Write-BuildLog "Saving package to $($plan.Destination)..."
        Export-ConsolePackage -Package $plan.Package -Destination $plan.Destination -Overwrite:([bool]$requestData.Overwrite)
    }
    @{ Success = $true; Package = $plan.Destination; Output = $(if ($delivery -eq 'sd') { $plan.Destination } else { Split-Path -Parent $plan.Destination })
       Target = $plan.Target; SoundWarnings = $script:SoundWarnings; Delivery=$delivery; Backup=$backup; Device=$plan.Device; Model=$deployed.Model } |
        ConvertTo-Json | Set-Content -LiteralPath $resultPath -Encoding UTF8
    Write-BuildLog "Ready: $($plan.Destination)"
    exit 0
} catch {
    $message = $_.Exception.Message
    Write-BuildLog "ERROR: $message"
    @{ Success = $false; Error = $message; RestartRequired = [bool]$script:RestartRequired } | ConvertTo-Json | Set-Content -LiteralPath $resultPath -Encoding UTF8
    if ($script:RestartRequired) { exit 3010 }
    exit 1
} finally {
    if ($hasBuildLock) { $buildLock.ReleaseMutex() }
    if ($buildLock) { $buildLock.Dispose() }
}
