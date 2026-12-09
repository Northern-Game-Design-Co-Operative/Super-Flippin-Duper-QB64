# Windows ADB deployment shared by the GUI and headless worker.
function Find-SfdAdb {
    $candidates = @($env:QB64_ADB, (Join-Path $env:LOCALAPPDATA 'Android/Sdk/platform-tools/adb.exe'))
    foreach ($sdk in @($env:ANDROID_HOME, $env:ANDROID_SDK_ROOT)) {
        if ($sdk) { $candidates += Join-Path $sdk 'platform-tools/adb.exe' }
    }
    $command = Get-Command adb.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($command) { $candidates += $command.Source }
    foreach ($candidate in $candidates) {
        if ($candidate -and (Test-Path -LiteralPath $candidate -PathType Leaf)) { return [IO.Path]::GetFullPath($candidate) }
    }
    throw 'Android Platform Tools (adb.exe) were not found. Install them in the Android SDK, add platform-tools to PATH, or set QB64_ADB to adb.exe. See CHROMECAST.md.'
}

function Assert-SfdAndroidDevice([string]$Device) {
    if (-not $Device -or $Device -notmatch '^[A-Za-z0-9][A-Za-z0-9._:\[\]-]*$') {
        throw 'Choose a paired Chromecast device or enter its Wireless debugging IP address and connection port (not the pairing port).'
    }
    if ($Device -match '^\d+\.\d+\.\d+\.\d+$') { throw 'Include the connection port after the IP address, as shown on the main Wireless debugging screen (IP:port).' }
}

function ConvertTo-SfdNativeArgument([string]$Value) {
    # CommandLineToArgvW quoting, including trailing backslashes. No shell.
    '"' + [regex]::Replace([regex]::Replace($Value, '(\\*)"', '$1$1\"'), '(\\+)$', '$1$1') + '"'
}

function Invoke-SfdAdb {
    param([string]$Adb, [string[]]$Arguments, [int]$TimeoutSeconds=15)
    $start = New-Object Diagnostics.ProcessStartInfo
    $start.FileName = $Adb
    $start.Arguments = ($Arguments | ForEach-Object { ConvertTo-SfdNativeArgument $_ }) -join ' '
    $start.UseShellExecute=$false; $start.CreateNoWindow=$true
    $start.RedirectStandardOutput=$true; $start.RedirectStandardError=$true
    $process = [Diagnostics.Process]::Start($start)
    try {
        $stdout=$process.StandardOutput.ReadToEndAsync(); $stderr=$process.StandardError.ReadToEndAsync()
        if (-not $process.WaitForExit($TimeoutSeconds * 1000)) {
            $process.Kill()
            throw 'ADB timed out. Wake the Chromecast and check Wireless debugging; its connection port may have changed. The built APK is retained.'
        }
        $text = ($stdout.Result + "`n" + $stderr.Result).Trim()
        if ($process.ExitCode -ne 0) { throw "ADB failed: $text" }
        return $text
    } finally { $process.Dispose() }
}

function Get-SfdAndroidDevices {
    $listing = Invoke-SfdAdb (Find-SfdAdb) @('devices','-l')
    foreach ($line in ($listing -split '\r?\n')) {
        if ($line -match '^(\S+)\s+device(?:\s|$)') { $Matches[1] }
    }
}

function Connect-SfdChromecast([string]$Device) {
    Assert-SfdAndroidDevice $Device
    $adb = Find-SfdAdb
    if ($Device -match ':\d+$') {
        $connection = Invoke-SfdAdb $adb @('connect',$Device)
        if ($connection -match '(?i)failed|cannot|unable|refused') { throw "Could not connect to Chromecast: $connection. Check its current Wireless debugging IP address and port; pair with adb pair if needed." }
    }
    if ($Device -match '\._adb-tls-connect\._tcp$') {
        # A remembered mDNS identity survives port changes. Give a freshly
        # started ADB server time to rediscover this specific paired device.
        $null = Invoke-SfdAdb $adb @('-s',$Device,'wait-for-device') 15
    }
    try { $state = Invoke-SfdAdb $adb @('-s',$Device,'get-state') }
    catch { throw "Chromecast is not ready: $($_.Exception.Message). Toggle Wireless debugging off/on and use its current connection IP:port. Pair this PC first if it is not listed as paired." }
    if ($state.Trim() -ne 'device') { throw 'The selected Chromecast is not authorized or is offline. Enable Wireless debugging and complete ADB pairing first.' }
    $features = Invoke-SfdAdb $adb @('-s',$Device,'shell','pm','list','features')
    if ($features -notmatch 'android.software.leanback') { throw 'The selected device does not report Android TV support. Select your Chromecast with Google TV.' }
    $model = Invoke-SfdAdb $adb @('-s',$Device,'shell','getprop','ro.product.model')
    [pscustomobject]@{ Adb=$adb; Device=$Device; Model=$model.Trim() }
}

function Install-SfdChromecast {
    param([string]$Package, [string]$Metadata, [string]$Device, [scriptblock]$Log={param($message) Write-Verbose $message})
    if (-not (Test-Path -LiteralPath $Package -PathType Leaf)) { throw 'The Chromecast APK is missing; compile the game first.' }
    $build = Get-Content -LiteralPath $Metadata -Raw | ConvertFrom-Json
    if ($build.target -ne 'chromecast' -or $build.application_id -notmatch '^[A-Za-z][A-Za-z0-9_]*(\.[A-Za-z][A-Za-z0-9_]*)+$') { throw 'Invalid Chromecast build metadata; refusing to install an unidentified package.' }
    $connected = Connect-SfdChromecast $Device
    & $Log "Installing on $($connected.Model) ($Device). Existing app data is preserved."
    $null = Invoke-SfdAdb $connected.Adb @('-s',$Device,'shell','input','keyevent','KEYCODE_WAKEUP')
    & $Log 'Watch the TV for any Android app-verification prompt. Installation requires its approval.'
    try { $installed = Invoke-SfdAdb $connected.Adb @('-s',$Device,'install','--no-incremental','-r',[IO.Path]::GetFullPath($Package)) 180 }
    catch {
        if ($_.Exception.Message -match 'INSTALL_FAILED_VERIFICATION_FAILURE') {
            throw "Android declined app verification. The game was not installed. Review the TV's installation prompt when you retry; the compiler does not override that decision. APK retained at $Package"
        }
        throw
    }
    if ($installed -notmatch '(?m)^Success\s*$') { throw "Chromecast installation failed: $installed. The APK is retained. Signature conflicts require the original signing key; the compiler will not uninstall your game or erase its saves." }
    & $Log 'Installation succeeded. Starting the game on the TV...'
    $component = $build.application_id + '/com.jdvideogameproductions.qb64.GameActivity'
    $launch = Invoke-SfdAdb $connected.Adb @('-s',$Device,'shell','am','start','-W','-n',$component) 30
    if ($launch -match '(?im)^Error|Exception|Status:\s*(?!ok\b)\S+') { throw "The APK was installed, but Android could not launch it: $launch" }
    if ($launch -notmatch '(?im)Status:\s*ok\b|brought to the front|delivered to currently running') { throw "The APK was installed, but its launch could not be confirmed: $launch" }
    [pscustomobject]@{ Device=$Device; Model=$connected.Model; ApplicationId=$build.application_id }
}
