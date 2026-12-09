<#
.SYNOPSIS
Build a QB64 game for Atari GameStation Go, iiRcade or Chromecast with Google TV using Debian-based WSL.
.EXAMPLE
.\build-console.ps1 setup
.EXAMPLE
.\build-console.ps1 doctor
.EXAMPLE
.\build-console.ps1 go '.\My Game.bas' -Assets '.\My Assets'
.EXAMPLE
.\build-console.ps1 iircade .\game.bas -Name 'My Game' -AppId com.example.mygame
#>
[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [ValidateSet('go', 'gamestation-go', 'iircade', 'chromecast', 'setup', 'doctor', 'help')]
    [string]$Target = 'help',

    [Parameter(Position = 1)]
    [string]$Source,

    [string]$Assets,
    [string]$DependenciesFile,
    [switch]$AnalyzeDependencies,
    [string]$Output,
    [string]$Name,
    [string]$AppId,
    [ValidateSet('armeabi-v7a', 'arm64-v8a')]
    [string[]]$AndroidAbi,
    [int]$AndroidMinApi,
    [int]$AndroidTargetApi,
    [ValidatePattern('^(auto|[1-9][0-9]*)$')][string]$Jobs = 'auto',
    [switch]$NoBuildCache,
    [switch]$Check,
    [switch]$Help,
    [string]$Distro = $env:QB64_WSL_DISTRO
)

$ErrorActionPreference = 'Stop'
$Target = $Target.ToLowerInvariant()
if ($Target -eq 'doctor' -and $Source) { $Source = $Source.ToLowerInvariant() }
if ($Help -or $Target -eq 'help') {
    Write-Output @'
Build a QB64 game for Atari GameStation Go, iiRcade or Chromecast with Google TV.

  .\build-console.ps1 setup
  .\build-console.ps1 doctor [go|iircade|chromecast]
  .\build-console.ps1 go .\game.bas
  .\build-console.ps1 iircade .\game.bas
  .\build-console.ps1 chromecast .\game.bas  (experimental Google TV APK)

Options:
  -Assets DIR   Files your game opens at runtime
  -AnalyzeDependencies   Export dependency diagnostics without WSL or compilation
  -DependenciesFile FILE  Output JSON for -AnalyzeDependencies
  -Output DIR   Dedicated build folder; replaced on successful rebuild
  -Name NAME    GSG executable name or Android launcher display name
  -AppId ID     Stable Android package ID, e.g. com.example.mygame
  -AndroidAbi ABI[,ABI]  armeabi-v7a or arm64-v8a (default: both)
  -AndroidMinApi N       Minimum Android API, at least 21 (default: 23)
  -AndroidTargetApi N    Android behavior target API (default: 28)
  -Distro NAME  WSL distribution (default: QB64_WSL_DISTRO or WSL default)
  -Jobs auto|N  Compilation workers (default: automatic)
  -NoBuildCache Bypass compiled artifact reuse
  -Check        Check inputs and installed tools without building/downloading
  -Help         Show this help without starting WSL

Quote paths and names containing spaces. Requires x86-64 Debian-based WSL.
Setup installs packages. The first build downloads pinned toolchains.
Results: .build\console\<source>-<target>\game-station-go.zip or game.apk
Guide: tools\console\README.md
'@
    exit 0
}
$isBuild = $Target -in @('go', 'gamestation-go', 'iircade', 'chromecast')
if ($isBuild) {
    if (-not $Source -or -not (Test-Path -LiteralPath $Source -PathType Leaf)) {
        throw 'Specify a BASIC source file, for example .\build-console.ps1 go .\mygame.bas'
    }
    if ($Assets -and -not (Test-Path -LiteralPath $Assets -PathType Container)) {
        throw "Assets directory not found: $Assets"
    }
    if($AnalyzeDependencies) {
        $dependencyTarget=if($Target -eq 'gamestation-go') {'go'} else {$Target}
        & (Join-Path $PSScriptRoot 'tools/console/desktop-headless.ps1') -Source $Source -Target $dependencyTarget -Assets $Assets -DependenciesFile $DependenciesFile -AnalyzeDependencies
        exit $LASTEXITCODE
    }
} elseif ($Assets -or $Output -or $Name -or $AppId -or $Check -or $AndroidAbi -or
          $PSBoundParameters.ContainsKey('AndroidMinApi') -or $PSBoundParameters.ContainsKey('AndroidTargetApi')) {
    throw "$Target does not accept build options. Run .\build-console.ps1 -Help for examples."
} elseif ($Target -eq 'setup' -and $Source) {
    throw 'setup takes no source file.'
} elseif ($Target -eq 'doctor' -and $Source -and $Source -notin @('go', 'gamestation-go', 'iircade', 'chromecast')) {
    throw 'Usage: .\build-console.ps1 doctor [go|iircade|chromecast]'
}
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
if ($isBuild) {
    $buildArgs += ConvertTo-LinuxPath $Source
    if ($Assets) { $buildArgs += @('--assets', (ConvertTo-LinuxPath $Assets)) }
    if ($Output) { $buildArgs += @('--output', (ConvertTo-LinuxPath $Output)) }
    if ($Name) { $buildArgs += "--name=$Name" }
    if ($AppId) { $buildArgs += @('--app-id', $AppId) }
    foreach ($abi in $AndroidAbi) { $buildArgs += @('--android-abi', $abi) }
    if ($PSBoundParameters.ContainsKey('AndroidMinApi')) { $buildArgs += @('--android-min-api', "$AndroidMinApi") }
    if ($PSBoundParameters.ContainsKey('AndroidTargetApi')) { $buildArgs += @('--android-target-api', "$AndroidTargetApi") }
    $buildArgs += @('--jobs', $Jobs)
    if ($NoBuildCache) { $buildArgs += '--no-build-cache' }
    if ($Check) { $buildArgs += '--check' }
} elseif ($Target -eq 'doctor' -and $Source) {
    $buildArgs += $Source
}

$environment = @()
if (($Target -in @('iircade', 'chromecast') -or ($Target -eq 'doctor' -and $Source -ne 'go')) -and $env:LOCALAPPDATA) {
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
