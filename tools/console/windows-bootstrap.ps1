param([switch]$MachineSetup, [string]$Msi)
$ErrorActionPreference = 'Stop'
$script:WslHash = '2313efc5873e3f8552f42e77f950fabd913c0289078fa89d2100f3421a525eaa'
$script:DebianHash = '1e6e7ca511b93bafc42241ad75a24d3a61d0ff7191dfcd2337b8c61b142d978b'
$script:ManagedDistro = 'SFD-QB64-Debian12'

function Initialize-Downloader {
    if (-not ('Qb64Download' -as [type])) { Add-Type -Path (Join-Path $PSScriptRoot 'segmented-download.cs') }
}
function Get-VerifiedDownload([string[]]$Urls, [string]$Hash, [string]$Destination) {
    Initialize-Downloader
    $task = [Qb64Download]::Start($Urls, $Hash, $Destination)
    do {
        $line = ''
        while ([Qb64Download]::Messages.TryDequeue([ref]$line)) { Write-BuildLog $line }
        if (-not $task.IsCompleted) { Start-Sleep -Milliseconds 200 }
    } until ($task.IsCompleted)
    $task.GetAwaiter().GetResult()
    $line = ''
    while ([Qb64Download]::Messages.TryDequeue([ref]$line)) { Write-BuildLog $line }
}
function Invoke-WslProbe([string[]]$Arguments) {
    if (-not (Test-Path -LiteralPath "$env:SystemRoot/System32/wsl.exe")) {
        return [pscustomobject]@{ Code = 127; Text = 'WSL is not installed.' }
    }
    $ErrorActionPreference = 'Continue'
    $output = & "$env:SystemRoot/System32/wsl.exe" @Arguments 2>&1
    $code = $LASTEXITCODE
    [pscustomobject]@{ Code = $code; Text = (($output | ForEach-Object { $_.ToString() }) -join "`n") -replace '\x00', '' }
}
function Install-DebianDownloadBootstrap {
    $probe = Invoke-BuildWsl -Command @('sh', '-c', 'command -v python3 >/dev/null && test -s /etc/ssl/certs/ca-certificates.crt') -AllowFailure
    if ($probe -eq 0) { return }
    Write-BuildLog 'QB64_STAGE: Preparing Debian downloads'
    $null = Invoke-BuildWsl -AsRoot -Command @('apt-get', '-o', 'Acquire::Retries=3', 'update')
    $plan = Invoke-BuildWsl -AsRoot -Command @('apt-get', '-o', 'Acquire::ForceHash=sha256', '--print-uris', '--download-only', '--yes', '--no-install-recommends', 'install', 'python3', 'ca-certificates') -Capture
    $null = Invoke-BuildWsl -AsRoot -Command @('mkdir', '-p', '/var/cache/apt/archives/partial')
    $cache = Join-Path $env:LOCALAPPDATA 'SuperFlippinDuperQB64/downloads/debs'
    foreach ($line in ($plan -split '\r?\n')) {
        if (-not $line.StartsWith("'")) { continue }
        if ($line -notmatch "^'([^']+)' (\S+) (\d+) SHA256:([a-fA-F0-9]{64})$") { throw 'APT did not provide SHA-256 download metadata.' }
        $url = $Matches[1]; $filename = $Matches[2]; $hash = $Matches[4]
        if ([IO.Path]::GetFileName($filename) -ne $filename) { throw 'Unsafe APT filename.' }
        $urls = @($url.Replace('http:', 'https:'))
        if ($url.StartsWith('http://deb.debian.org/debian/')) {
            $urls += $url.Replace('http://deb.debian.org/debian/', 'https://ftp.debian.org/debian/')
            $urls += $url.Replace('http://deb.debian.org/debian/', 'https://mirror.csclub.uwaterloo.ca/debian/')
        }
        Write-BuildLog "Downloading $filename..."
        $local = Join-Path $cache $filename
        Get-VerifiedDownload $urls $hash $local
        $null = Invoke-BuildWsl -AsRoot -Command @('cp', (Convert-BuildPath $local), ('/var/cache/apt/archives/' + $filename))
    }
    $null = Invoke-BuildWsl -AsRoot -Command @('env', 'DEBIAN_FRONTEND=noninteractive', 'apt-get', '--no-download', 'install', '-y', '--no-install-recommends', 'python3', 'ca-certificates')
}
function Install-WslMachine {
    # This helper alone elevates. Distro registration stays with the original Windows user,
    # including when UAC asks a standard user for another account's administrator credentials.
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    if (-not ([Security.Principal.WindowsPrincipal]::new($identity)).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { throw 'Administrator access is required to enable WSL.' }
    if ((Get-FileHash -LiteralPath $Msi -Algorithm SHA256).Hash -ine $script:WslHash) { throw 'WSL installer checksum mismatch.' }
    $signature = Get-AuthenticodeSignature -LiteralPath $Msi
    if ($signature.Status -ne 'Valid' -or $signature.SignerCertificate.Subject -notmatch 'O=Microsoft Corporation(?:,|$)') { throw 'WSL installer must have a valid Microsoft signature.' }
    $restart = $false
    foreach ($feature in @('VirtualMachinePlatform', 'Microsoft-Windows-Subsystem-Linux')) {
        $state = Get-WindowsOptionalFeature -Online -FeatureName $feature
        if ($state.State -eq 'EnablePending') { $restart = $true; continue }
        if ($state.State -ne 'Enabled') {
            $result = Enable-WindowsOptionalFeature -Online -FeatureName $feature -All -NoRestart
            $restart = $restart -or $result.RestartNeeded -or $state.State -eq 'EnablePending'
        }
    }
    $process = Start-Process -FilePath "$env:SystemRoot/System32/msiexec.exe" -ArgumentList @('/i', ('"' + $Msi + '"'), '/qn', '/norestart', '/l*v', ('"' + $Msi + '.msi.log"')) -WindowStyle Hidden -PassThru -Wait
    if ($process.ExitCode -notin @(0, 3010, 1638)) { throw "WSL installation failed (Windows Installer code $($process.ExitCode))." }
    if ($restart -or $process.ExitCode -eq 3010) { return 3010 }
    return 0
}
function Ensure-BuildDistro([string]$Distro, [bool]$AllowSetup) {
    if (-not [Environment]::Is64BitOperatingSystem -or $env:PROCESSOR_ARCHITECTURE -ne 'AMD64') { throw 'This release requires x86-64 Windows.' }
    $version = [Environment]::OSVersion.Version
    if ($version.Build -lt 19041) { throw 'Windows 10 version 2004 (build 19041) or newer is required.' }
    if ($Distro) {
        $probe = Invoke-WslProbe @('--distribution', $Distro, '--exec', 'true')
        if ($probe.Code -ne 0) { throw "Could not start the selected WSL distribution '$Distro': $($probe.Text)" }
        return $Distro
    }
    $base = Join-Path $env:LOCALAPPDATA 'SuperFlippinDuperQB64'
    $cache = Join-Path $base 'downloads'
    $installed = Invoke-WslProbe @('--list', '--quiet')
    if ($installed.Code -eq 0 -and ($installed.Text -split '\r?\n' | ForEach-Object { $_.Trim() }) -contains $script:ManagedDistro) {
        $probe = Invoke-WslProbe @('-d', $script:ManagedDistro, '--exec', 'true')
        if ($probe.Code -ne 0) { throw "Debian could not start. Restart Windows if setup requested it. Check that hardware virtualization is enabled in firmware. $($probe.Text)" }
        return $script:ManagedDistro
    }
    if (-not $AllowSetup) { throw 'The Debian 12 build environment is missing. Compile without --check/--no-setup to install it automatically, or select an existing distro.' }
    $null = New-Item -ItemType Directory -Path $cache -Force
    $engine = Invoke-WslProbe @('--status')
    $engineVersion = Invoke-WslProbe @('--version')
    if ($engine.Code -ne 0 -or $engineVersion.Code -ne 0) {
        Write-BuildLog 'QB64_STAGE: Installing Windows Linux support'
        $msiPath = Join-Path $cache 'wsl.3.0.5.0.x64.msi'
        Get-VerifiedDownload @('https://github.com/microsoft/WSL/releases/download/3.0.5/wsl.3.0.5.0.x64.msi') $script:WslHash $msiPath
        Write-BuildLog 'Windows will request administrator approval to install WSL. Debian itself will be registered for your account.'
        $arguments = '-NoProfile -ExecutionPolicy Bypass -File "' + (Join-Path $PSScriptRoot 'windows-bootstrap.ps1') + '" -MachineSetup -Msi "' + $msiPath + '"'
        try { $process = Start-Process -FilePath "$env:SystemRoot/System32/WindowsPowerShell/v1.0/powershell.exe" -Verb RunAs -ArgumentList $arguments -WindowStyle Hidden -PassThru -Wait }
        catch { throw "Windows setup was not authorized or could not start. Compile again and accept the administrator prompt. $($_.Exception.Message)" }
        if ($process.ExitCode -eq 3010) { $script:RestartRequired = $true; throw 'Windows setup is complete. Restart Windows, reopen this app and click Compile to continue. Downloads are cached; no Debian username or password setup is needed.' }
        if ($process.ExitCode -ne 0) { throw "Windows setup failed (exit $($process.ExitCode)). See $msiPath.setup.log" }
    }
    Write-BuildLog 'QB64_STAGE: Downloading Debian 12'
    $archive = Join-Path $cache 'debian12-amd64.tar.gz'
    Get-VerifiedDownload @('https://raw.githubusercontent.com/debuerreotype/docker-debian-artifacts/865e49bb5782df1fa4b4c4d8d474e3583b67bfda/bookworm/oci/blobs/rootfs.tar.gz', 'https://github.com/debuerreotype/docker-debian-artifacts/raw/865e49bb5782df1fa4b4c4d8d474e3583b67bfda/bookworm/oci/blobs/rootfs.tar.gz') $script:DebianHash $archive
    Write-BuildLog 'QB64_STAGE: Installing Debian 12'
    $import = Invoke-WslProbe @('--import', $script:ManagedDistro, (Join-Path $base 'Debian12'), $archive, '--version', '2')
    Write-BuildLog $import.Text
    if ($import.Code -ne 0) { throw 'Debian import failed. Restart Windows if required and check that hardware virtualization is enabled in firmware, then Compile again. Existing distributions have not been removed.' }
    return $script:ManagedDistro
}

if ($MachineSetup) {
    try { $code = Install-WslMachine; exit $code }
    catch { $_ | Out-String | Set-Content -LiteralPath ($Msi + '.setup.log'); exit 1 }
}
