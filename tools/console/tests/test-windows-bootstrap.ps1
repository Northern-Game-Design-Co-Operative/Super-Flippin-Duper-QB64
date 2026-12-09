# Isolated control-flow tests: never installs a Windows feature or imports a distro.
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '../windows-bootstrap.ps1')
$oldLocal = $env:LOCALAPPDATA
$env:LOCALAPPDATA = Join-Path $PSScriptRoot '../../../.build/bootstrap-mock-tests'
$script:Calls = [Collections.Generic.List[string]]::new()
$script:Mode = 'missing'
function Write-BuildLog([string]$Message) { }
function Invoke-WslProbe([string[]]$Arguments) {
    $command = $Arguments -join ' '
    $script:Calls.Add($command)
    if ($command -eq '--list --quiet') {
        return [pscustomobject]@{ Code = 0; Text = $(if ($script:Mode -eq 'existing') { "SFD-QB64-Debian12`r`n" } else { '' }) }
    }
    if ($command -eq '--status') { return [pscustomobject]@{ Code = $(if ($script:Mode -eq 'engine') { 0 } else { 1 }); Text = '' } }
    return [pscustomobject]@{ Code = 0; Text = '' }
}
function Get-VerifiedDownload([string[]]$Urls, [string]$Hash, [string]$Destination) { $script:Calls.Add('download') }
function Start-Process {
    param($FilePath, $Verb, $ArgumentList, $WindowStyle, [switch]$PassThru, [switch]$Wait)
    if ($Verb -ne 'RunAs' -or $WindowStyle -ne 'Hidden') { throw 'Wrong elevation settings.' }
    $script:Calls.Add('elevate')
    if ($script:Mode -eq 'cancel') { throw 'UAC cancelled' }
    return [pscustomobject]@{ ExitCode = $(if ($script:Mode -eq 'reboot') { 3010 } else { 0 }) }
}
function Assert($Condition, $Message) { if (-not $Condition) { throw $Message } }
try {
    $failed = $false
    try { Ensure-BuildDistro '' $false } catch { $failed = $_.Exception.Message -match 'missing' }
    Assert $failed 'Read-only mode must reject missing environment.'
    Assert (-not $script:Calls.Contains('download')) 'Read-only mode downloaded something.'
    $script:Calls.Clear()
    Assert ((Ensure-BuildDistro 'My Debian' $false) -eq 'My Debian') 'Explicit distro was not retained.'
    Assert ($script:Calls.Count -eq 1) 'Explicit distro unexpectedly provisioned Windows.'
    $script:Mode = 'existing'; $script:Calls.Clear()
    Assert ((Ensure-BuildDistro '' $true) -eq 'SFD-QB64-Debian12') 'Existing managed distro was not reused.'
    Assert (-not $script:Calls.Contains('download')) 'Existing distro downloaded again.'
    $script:Mode = 'engine'; $script:Calls.Clear()
    Assert ((Ensure-BuildDistro '' $true) -eq 'SFD-QB64-Debian12') 'Missing distro was not imported.'
    Assert (-not $script:Calls.Contains('elevate')) 'Working WSL should not elevate.'
    Assert (($script:Calls -join '|') -match '--import SFD-QB64-Debian12') 'Expected dedicated import.'
    $script:Mode = 'reboot'; $script:Calls.Clear(); $script:RestartRequired = $false
    $failed = $false
    try { Ensure-BuildDistro '' $true } catch { $failed = $_.Exception.Message -match 'Restart Windows' }
    Assert ($failed -and $script:RestartRequired) 'Reboot requirement was not preserved.'
    Assert (($script:Calls -join '|') -notmatch '--import') 'Import must wait until after reboot.'
    $script:Mode = 'cancel'; $script:Calls.Clear()
    $failed = $false
    try { Ensure-BuildDistro '' $true } catch { $failed = $_.Exception.Message -match 'not authorized' }
    Assert $failed 'UAC cancellation must produce a retry instruction.'
    Assert (($script:Calls -join '|') -notmatch '--import') 'Cancelled setup must not import.'
    Write-Output 'Bootstrap checks passed: read-only, explicit/existing distro, automatic import, elevation, reboot and UAC cancellation.'
} finally { $env:LOCALAPPDATA = $oldLocal }
