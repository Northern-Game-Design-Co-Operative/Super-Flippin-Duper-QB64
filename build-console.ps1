[CmdletBinding()]
param(
    [Parameter(Mandatory, Position = 0)]
    [ValidateSet('go', 'gamestation-go', 'iircade', 'setup')]
    [string]$Target,

    [Parameter(Position = 1)]
    [string]$Source,

    [string]$Assets,
    [string]$Output,
    [string]$Name,
    [string]$AppId,
    [string]$Distro = $env:QB64_WSL_DISTRO
)

$ErrorActionPreference = 'Stop'
if (-not (Get-Command wsl.exe -ErrorAction SilentlyContinue)) {
    throw 'Install a Debian-based WSL distribution to build QB64 console games.'
}
$wslArgs = @()
if ($Distro) { $wslArgs += @('--distribution', $Distro) }

function ConvertTo-LinuxPath([string]$Path) {
    $absolute = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path)
    $linuxPath = & wsl.exe @wslArgs --exec wslpath -a $absolute
    if ($LASTEXITCODE -ne 0 -or -not $linuxPath) { throw "WSL could not resolve $absolute." }
    return ([string]$linuxPath).Trim()
}

$buildArgs = @($Target)
if ($Target -ne 'setup') {
    if (-not $Source -or -not (Test-Path -LiteralPath $Source -PathType Leaf)) {
        throw 'Specify a BASIC source file, for example .\build-console.ps1 go .\mygame.bas'
    }
    $buildArgs += ConvertTo-LinuxPath $Source
    if ($Assets) { $buildArgs += @('--assets', (ConvertTo-LinuxPath $Assets)) }
    if ($Output) { $buildArgs += @('--output', (ConvertTo-LinuxPath $Output)) }
    if ($Name) { $buildArgs += @('--name', $Name) }
    if ($AppId) { $buildArgs += @('--app-id', $AppId) }
}

$environment = @()
if ($Target -eq 'iircade' -and $env:LOCALAPPDATA) {
    $androidJar = Join-Path $env:LOCALAPPDATA 'Android\Sdk\platforms\android-34\android.jar'
    if (Test-Path -LiteralPath $androidJar -PathType Leaf) {
        $environment += "QB64_ANDROID_JAR=$(ConvertTo-LinuxPath $androidJar)"
    }
}

Push-Location -LiteralPath $PSScriptRoot
try {
    & wsl.exe @wslArgs --exec env @environment bash tools/console/build.sh @buildArgs
    $result = $LASTEXITCODE
} finally {
    Pop-Location
}
exit $result
