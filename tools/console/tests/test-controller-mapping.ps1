$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '../desktop-common.ps1')
function Assert($Condition, [string]$Message) { if (-not $Condition) { throw $Message } }
$default = Get-SfdControllerMapping
Assert ($default.A -eq 'space' -and $default.B -eq 'lctrl') 'Defaults must preserve existing games.'
Assert ($default.DpadAutoFire -eq 'off' -and $default.DpadAutoFireRate -eq 20 -and $default.DpadAutoFireMode -eq 'taps' -and $default.DpadPressDurationMs -eq 25 -and $default.DpadRepeatDelayMs -eq 0) 'Old profiles must gain OFF-by-default D-Pad settings.'
foreach ($bad in @(@{DpadAutoFire=$true}, @{DpadAutoFireMode='turbo'}, @{DpadAutoFireRate='20'}, @{DpadAutoFireRate=20.0}, @{DpadAutoFireRate=$true}, @{DpadAutoFireRate=0}, @{DpadAutoFireRate=61}, @{DpadPressDurationMs=50}, @{DpadRepeatDelayMs=-1}, @{DpadRepeatDelayMs=5001})) {
    $rejected=$false
    try { $null=Get-SfdControllerMapping $bad } catch { $rejected=$true }
    Assert $rejected 'Invalid D-Pad timing must be rejected.'
}
Assert ($default.LightA -eq 'auto' -and $default.LightTrackball -eq 'auto') 'Existing profiles must gain Automatic Smart Lights.'
$selected = Get-SfdControllerMapping ([pscustomobject]@{ Left='a'; A='z'; B='z'; LightA='off'; LightR2='on' })
Assert ($selected.Right -eq 'right' -and $selected.A -eq $selected.B) 'Partial profiles and duplicate bindings must be supported.'
$expanded = Get-SfdControllerMapping @{ X='space'; Y='space'; Keypad1='space'; TrackballLeft='space'; SpinnerLeft='space'; TrackballMode='keys'; GoMode='spinner' }
Assert ($expanded.X -eq $expanded.Keypad1 -and $expanded.Y -eq $expanded.TrackballLeft -and $expanded.SpinnerLeft -eq 'space') 'Any controls may share the same key.'
Assert ($expanded.Home -eq 'exit' -and $expanded.Keypad9 -eq '9') 'Old profiles must gain the new defaults.'
foreach ($bad in @(@{ InvalidButton='x' }, @{ A='invalid' }, @{ A=32 }, @{ A=$null }, @{ left='a' }, @{ LightA=$true }, @{ LightA='255' }, @{ LightHome='on' }, 'wasd')) {
    $rejected = $false
    try { $null = Get-SfdControllerMapping $bad } catch { $rejected = $true }
    Assert $rejected 'Invalid controls must be rejected.'
}
$folder = Join-Path $script:ConsoleRoot ('.build/controller-tests/' + [Guid]::NewGuid().ToString('N'))
$path = Join-Path $folder 'controls.json'
$auto=Get-SfdControllerMapping @{DpadAutoFire='on';DpadAutoFireRate=60;DpadAutoFireMode='taps';DpadPressDurationMs=16;DpadRepeatDelayMs=350}
Save-SfdControllerMapping $path $auto
$autoReloaded=Get-SfdControllerMapping (Get-Content -LiteralPath $path -Raw | ConvertFrom-Json)
Assert ($autoReloaded.DpadAutoFireRate -is [int] -and $autoReloaded.DpadAutoFireRate -eq 60 -and $autoReloaded.DpadRepeatDelayMs -eq 350 -and $autoReloaded.DpadAutoFire -eq 'on') 'Auto firing must round trip with integer timing.'
Assert ((Get-SfdControllerSummary $autoReloaded) -eq 'WAV Raiders / Default') 'Auto firing must not change the key preset label.'
Save-SfdControllerMapping $path $selected
$reloaded = Get-SfdControllerMapping (Get-Content -LiteralPath $path -Raw | ConvertFrom-Json)
Assert ($reloaded.A -eq 'z' -and $reloaded.B -eq 'z') 'Saved mappings must round trip.'
Assert ($reloaded.LightA -eq 'off' -and $reloaded.LightR2 -eq 'on') 'Smart Lights must persist with each game profile.'
Assert ((Get-SfdControllerSummary @{LightA='off'}) -eq 'WAV Raiders / Default') 'Lighting overrides must not change the keyboard preset.'
Save-SfdControllerMapping $path $default
Assert ((Get-SfdControllerMapping (Get-Content -LiteralPath $path -Raw | ConvertFrom-Json)).A -eq 'space') 'Restoring defaults must replace custom settings.'
$source = Join-Path $script:ConsoleRoot 'tools/console/smoke.bas'
$go = Get-SfdControllerSettingsPath $source go
$android = Get-SfdControllerSettingsPath $source iircade
Assert ($go -ne $android) 'Targets must keep independent mappings.'
$tv = Get-SfdControllerSettingsPath $source chromecast
Assert ($tv -ne $go -and $tv -ne $android) 'Chromecast must keep its own controller profile.'
$plan = Get-ConsoleBuildPlan -Source $source -Controls $selected
Assert ($plan.Controls.A -eq 'z') 'Build plan must retain the selected controls.'
$autoPlan=Get-ConsoleBuildPlan -Source $source -Controls $autoReloaded
Assert ($autoPlan.Controls.DpadAutoFireRate -eq 60 -and $autoPlan.Controls.DpadAutoFire -eq 'on') 'Build plan must retain D-Pad settings.'
Write-Output 'Controller profile checks passed: defaults, validation, duplicate bindings, persistence, reset and target isolation.'
