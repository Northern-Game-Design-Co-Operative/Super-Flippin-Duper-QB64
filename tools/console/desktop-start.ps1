param(
    [string]$Source, [switch]$PrepareOnly, [switch]$Headless,
    [string]$Target = 'go', [string]$Demo, [string]$Assets,
    [string]$Distro = $env:QB64_WSL_DISTRO,
    [ValidatePattern('^(auto|[1-9][0-9]*)$')][string]$Jobs = 'auto', [switch]$NoBuildCache,
    [switch]$Check, [switch]$NoSetup, [switch]$Help, [string]$OutputFile, [switch]$Overwrite, [switch]$PrepareTools, [switch]$ShareCompiler,
    [string]$Name, [ValidateSet('package','sd','bundle','device')][string]$Delivery='package', [string]$SdCard, [string]$ArtworkFile, [string]$ControlsFile, [string]$Device,
    [string]$DependenciesFile, [switch]$AnalyzeDependencies
)
$ErrorActionPreference = 'Stop'
# Compatibility entry point for developers. Friends launch the prebuilt EXE.
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
$executable = Join-Path $root 'SuperFlippinDuperQB64.exe'
if ($Headless -or $PrepareTools -or $ShareCompiler -or $AnalyzeDependencies) {
    if (($Delivery -eq 'bundle' -or $ShareCompiler) -and -not $Check -and -not $Help -and -not (Test-Path -LiteralPath $executable)) {
        $null = & (Join-Path $PSScriptRoot 'package-desktop.ps1') -OutputExe $executable
        if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    }
    $env:SFD_QB64_EXE=$executable
    & (Join-Path $PSScriptRoot 'desktop-headless.ps1') -Source $Source -Target $Target -Demo $Demo -Assets $Assets -Distro $Distro -Jobs $Jobs -NoBuildCache:$NoBuildCache -Check:$Check -NoSetup:$NoSetup -Help:$Help -OutputFile $OutputFile -Overwrite:$Overwrite -Name $Name -Delivery $Delivery -SdCard $SdCard -ArtworkFile $ArtworkFile -ControlsFile $ControlsFile -PrepareTools:$PrepareTools -ShareCompiler:$ShareCompiler -Device $Device -DependenciesFile $DependenciesFile -AnalyzeDependencies:$AnalyzeDependencies
    exit $LASTEXITCODE
}
if ($PrepareOnly -or -not (Test-Path -LiteralPath $executable)) {
    $null = & (Join-Path $PSScriptRoot 'package-desktop.ps1') -OutputExe $executable
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}
if ($PrepareOnly) { Write-Output $executable; exit 0 }
if ($Source) { Start-Process -FilePath $executable -ArgumentList ('"' + $Source + '"') }
else { Start-Process -FilePath $executable }
