param([string]$BundleRoot, [switch]$ValidateUi)
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'gsg-tools.ps1')
. (Join-Path $PSScriptRoot 'gsg-desktop.ps1')
Show-GsgInstallDialog -BundleRoot $BundleRoot -ValidateUi:$ValidateUi
