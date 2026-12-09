param([string]$ReleaseZip=(Join-Path $PSScriptRoot '../../../dist/SuperFlippinDuperQB64-Windows.zip'))
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem
$root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../..'))
$work=Join-Path $root ('.build/e2e/' + [Guid]::NewGuid().ToString('N').Substring(0,8))
$null=[IO.Directory]::CreateDirectory($work)
[IO.Compression.ZipFile]::ExtractToDirectory([IO.Path]::GetFullPath($ReleaseZip),$work)
$app=Join-Path $work 'Super Flippin Duper QB64'
$exe=Join-Path $app 'SuperFlippinDuperQB64.exe'
$compiler=Join-Path $app 'compiler'
function Assert($Condition,[string]$Message) { if (-not $Condition) { throw $Message } }
function Run-App([string]$Label,[string]$Arguments,[string]$Program=$exe) {
    Write-Output "Running $Label from the extracted release..."
    $start=[Diagnostics.ProcessStartInfo]::new($Program,$Arguments)
    $start.UseShellExecute=$false; $start.CreateNoWindow=$true
    $start.RedirectStandardOutput=$true; $start.RedirectStandardError=$true
    $p=[Diagnostics.Process]::Start($start)
    try {
        $stdout=$p.StandardOutput.ReadToEndAsync(); $stderr=$p.StandardError.ReadToEndAsync()
        $p.WaitForExit()
        $text=$stdout.Result + $stderr.Result
        [IO.File]::WriteAllText((Join-Path $work "$Label.log"),$text)
        Assert ($p.ExitCode -eq 0) "$Label failed (exit $($p.ExitCode)):`n$text"
    } finally { $p.Dispose() }
    Write-Output "$Label passed."
}
Run-App 'lifecycle' '--self-test'
$env:SFD_QB64_EXE=$exe; $env:SFD_QB64_ROOT=$compiler
$runtime=Get-ChildItem -LiteralPath (Join-Path $compiler '.build/desktop/runtime') -Directory | Select-Object -First 1
. (Join-Path $runtime.FullName 'desktop-common.ps1')
. (Join-Path $runtime.FullName 'gsg-distribution.ps1')
function New-Card([string]$Name) {
    $card=Join-Path $work $Name
    foreach ($relative in @('Games','bin/AGSG_CCF_FE/themes/GSG')) { $null=[IO.Directory]::CreateDirectory((Join-Path $card $relative)) }
    Write-GsgUtf8 (Join-Path $card 'bin/AGSG_CCF_FE/extensions_cfg.txt') "Atari 2600:a26`n"
    Write-GsgUtf8 (Join-Path $card 'bin/AGSG_CCF_FE/launcher') 'fixture'
    Write-GsgUtf8 (Join-Path $card 'bin/AGSG_CCF_FE/launcher_options.txt') "theme=GSG`n"
    Write-GsgUtf8 (Join-Path $card 'start_local_sd.sh') '. /sdcard/start_local_sd_custom.sh'
    Write-GsgUtf8 (Join-Path $card 'start_local_sd_custom.sh') "# preserve other systems`n"
    Write-GsgUtf8 (Join-Path $card 'Games/Other game/save.dat') 'unrelated save'
    return $card
}
function Verify-Install([string]$Card,[string]$Id,[string]$Name) {
    $game=Join-Path $Card "bin/super-flippin-duper-qb64/$Id"
    $manifest=Get-Content -LiteralPath (Join-Path $game '.sfd-installed.json') -Raw | ConvertFrom-Json
    foreach ($entry in $manifest.Files.PSObject.Properties) {
        Assert ((Get-GsgHash (Join-Path $game $entry.Name)) -eq $entry.Value) "Installed hash mismatch: $($entry.Name)"
    }
    $bytes=[IO.File]::ReadAllBytes((Join-Path $game $Name))
    Assert ($bytes[0] -eq 127 -and $bytes[1] -eq 69 -and $bytes[2] -eq 76 -and $bytes[3] -eq 70 -and $bytes[4] -eq 1 -and $bytes[18] -eq 40 -and $bytes[19] -eq 0) 'Expected a real ARM32 ELF game executable.'
    Assert ([IO.File]::ReadAllText((Join-Path $Card "Games/Super Flippin Duper QB64/$Name.qb64")).Trim() -eq $Id) 'Menu ID does not match the installed game.'
    Assert ([IO.File]::ReadAllText((Join-Path $Card 'Games/Other game/save.dat')) -eq 'unrelated save') 'Installation changed an unrelated game.'
    Assert ([IO.File]::ReadAllText((Join-Path $Card 'start_local_sd_custom.sh')).StartsWith("# preserve other systems`n")) 'Installation changed another launch hook.'
    Assert (@(Get-ChildItem -LiteralPath (Join-Path $Card 'SFDQB64 Backups') -Directory).Count -gt 0) 'Installation did not retain original shared settings.'
}
$card=New-Card 'direct-card'
$art=@{}
foreach ($spec in $script:GsgArtSpecs) {
    $path=Join-Path $work ($spec.Key + '.png')
    $bitmap=[Drawing.Bitmap]::new($spec.Width,$spec.Height,[Drawing.Imaging.PixelFormat]::Format32bppArgb)
    try { $bitmap.SetPixel(0,0,[Drawing.Color]::Blue); $bitmap.Save($path,[Drawing.Imaging.ImageFormat]::Png) } finally { $bitmap.Dispose() }
    $art[$spec.Key]=$path
}
$artFile=Join-Path $work 'artwork.json'; Write-GsgUtf8 $artFile ($art | ConvertTo-Json)
Run-App 'wav-direct-sd' ('--headless --demo wav-raiders --target go --name "WAV Raiders" --delivery sd --sd-card "' + $card + '" --overwrite --artwork-file "' + $artFile + '"')
Verify-Install $card 'wav-raiders' 'WAV Raiders'
foreach ($asset in @('sprites.bmp', 'music.wav', 'laser.wav', 'burst.wav', 'shield.wav')) {
    Assert (Test-Path -LiteralPath (Join-Path $card "bin/super-flippin-duper-qb64/wav-raiders/assets/$asset")) "Generated WAV Raiders asset missing: $asset"
}
foreach ($spec in $script:GsgArtSpecs) {
    $relative=if ($spec.System) { "bin/AGSG_CCF_FE/themes/GSG/$($spec.Folder)/Super Flippin Duper QB64.png" } else { "Games/Super Flippin Duper QB64/$($spec.Folder)/WAV Raiders.png" }
    Assert ((Get-GsgHash (Join-Path $card $relative)) -eq (Get-GsgHash $art.($spec.Key))) "Artwork was not installed: $($spec.Key)"
}
$ants=Join-Path $work 'Imported Ants.zip'
Run-App 'ants-package' ('--headless --demo langtons-ants --target go --name "Imported Ants" --output "' + $ants + '"')
$antsGame=Expand-GsgPackage $ants (Join-Path $work 'ants-unpacked')
Assert ($antsGame.Name -eq 'Imported Ants') 'Ants package has the wrong menu name.'
Assert (Test-Path -LiteralPath (Join-Path $antsGame.Folder 'assets/LICENSE')) 'Imported demo license is missing.'
$bundle=Join-Path $work 'Simple Test installer.zip'
Run-App 'smoke-installer' ('--headless --demo smoke --target go --name "Simple Test" --delivery bundle --output "' + $bundle + '" --artwork-file "' + $artFile + '"')
$installer=Join-Path $work 'game-installer'; [IO.Compression.ZipFile]::ExtractToDirectory($bundle,$installer)
Run-App 'standalone-installer' '--self-test' (Join-Path $installer 'Install game.exe')
$bundleInfo=Get-Content -LiteralPath (Join-Path $installer 'gsg-bundle.json') -Raw | ConvertFrom-Json
Assert ((Get-GsgHash (Join-Path $installer $bundleInfo.Package)) -eq $bundleInfo.SHA256) 'Standalone installer payload hash does not match.'
$installArt=@{}; foreach ($entry in $bundleInfo.Artwork.PSObject.Properties) { $installArt[$entry.Name]=Join-Path $installer $entry.Value }
$secondCard=New-Card 'installer-card'
$null=Install-GsgPackage -Package (Join-Path $installer $bundleInfo.Package) -Card $secondCard -Artwork $installArt -Replace
Verify-Install $secondCard 'simple-test' 'Simple Test'
$results=@(Get-ChildItem -LiteralPath (Join-Path $compiler '.build/desktop/runs') -Filter result.json -Recurse | ForEach-Object { Get-Content -LiteralPath $_.FullName -Raw | ConvertFrom-Json })
Assert ($results.Count -eq 3 -and @($results | Where-Object { -not $_.Success -or $_.SoundWarnings -gt 0 }).Count -eq 0) 'All three real release builds must finish successfully without sound warnings.'
& (Join-Path $PSScriptRoot 'test-imported-games.ps1') -Exe $exe -OutputDirectory (Join-Path $work 'imported-games-go')
Write-Output "End-to-end release checks passed: hidden lifecycle, WAV Raiders direct install and all six artwork slots, Ants ZIP, Simple Test installer ZIP, standalone installer validation, ARM32 binaries, installed hashes, backups and unrelated-save preservation. Evidence: $work"
