param([Parameter(Mandatory=$true)][string]$RequestFile)
$ErrorActionPreference='Stop'
try {
    $request=Get-Content -LiteralPath $RequestFile -Raw | ConvertFrom-Json
    . (Join-Path $PSScriptRoot 'desktop-common.ps1')
    $result=@{ Success=$true; Analysis=(Invoke-SfdControlAnalysis $request.Source $request.Target) }
} catch { $result=@{Success=$false; Error=$_.Exception.Message} }
$destination=Join-Path (Split-Path -Parent $RequestFile) 'result.json'
[IO.File]::WriteAllText($destination,($result | ConvertTo-Json -Depth 12),[Text.UTF8Encoding]::new($false))
if (-not $result.Success) { exit 1 }
