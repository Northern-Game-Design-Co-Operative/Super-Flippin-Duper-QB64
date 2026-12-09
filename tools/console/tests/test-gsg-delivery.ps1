param([string]$Executable=(Join-Path $PSScriptRoot '../../../SuperFlippinDuperQB64.exe'))
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot '../desktop-common.ps1')
. (Join-Path $PSScriptRoot '../gsg-distribution.ps1')
function Assert($Condition,[string]$Message) { if (-not $Condition) { throw $Message } }
function Reject([scriptblock]$Action,[string]$Pattern) {
    try { & $Action | Out-Null } catch { if ($_.Exception.Message -notmatch $Pattern) { throw "Unexpected error (wanted $Pattern): $($_.Exception.Message)" }; return }
    throw "Expected rejection: $Pattern"
}
$work=Join-Path $script:ConsoleRoot ('.build/gsg-delivery-tests/' + [Guid]::NewGuid().ToString('N'))
$card=Join-Path $work 'card'; $game=Join-Path $work 'game'
foreach ($relative in @('Games','bin/AGSG_CCF_FE/themes/GSG','bin/other-system')) { $null=[IO.Directory]::CreateDirectory((Join-Path $card $relative)) }
Write-GsgUtf8 (Join-Path $card 'bin/AGSG_CCF_FE/extensions_cfg.txt') "Atari 2600:a26`n"
Write-GsgUtf8 (Join-Path $card 'bin/AGSG_CCF_FE/launcher') 'fixture'
Write-GsgUtf8 (Join-Path $card 'bin/AGSG_CCF_FE/launcher_options.txt') "theme=GSG`n"
Write-GsgUtf8 (Join-Path $card 'start_local_sd.sh') '. /sdcard/start_local_sd_custom.sh'
Write-GsgUtf8 (Join-Path $card 'start_local_sd_custom.sh') "# retain my custom setup`n"
Write-GsgUtf8 (Join-Path $card 'bin/other-system/save.dat') 'other game save'
foreach ($relative in @('launch.sh','go-display','go-menu.sh','My Game','licenses/LICENSE','assets/old.dat')) { Write-GsgUtf8 (Join-Path $game $relative) "version one $relative" }
Write-GsgUtf8 (Join-Path $game 'My Game.qb64') "my-game`n"
$package=Join-Path $work 'game.zip'; [IO.Compression.ZipFile]::CreateFromDirectory($game,$package)
Reject { Get-GsgCard $work } 'not a prepared'
Reject { Get-GsgSafePath $card '../outside' } 'Unsafe'
Reject { Get-GsgSafePath $card 'assets/NUL.txt' } 'Unsupported'
Reject { Get-GsgSafePath $card 'assets/end. /file' } 'Unsupported'
$art=@{}
foreach ($name in @('artwork','sfd-artwork.json','MENU IMAGES.txt','.sfd-installed.json')) { Assert ([bool](Get-GoGameNameError $name)) "Installer filenames must be reserved: $name" }
foreach ($spec in $script:GsgArtSpecs) {
    $path=Join-Path $work ($spec.Key + '.png')
    $bitmap=[Drawing.Bitmap]::new($spec.Width,$spec.Height,[Drawing.Imaging.PixelFormat]::Format32bppArgb)
    try { $bitmap.SetPixel(0,0,[Drawing.Color]::Red); $bitmap.Save($path,[Drawing.Imaging.ImageFormat]::Png) } finally { $bitmap.Dispose() }
    $null=Test-GsgImage $path $spec.Key; $art[$spec.Key]=$path
}
Reject { Test-GsgImage $art.Cover 'Screenshot' } '330 x 435.*324 x 243'
$bad=Join-Path $work 'renamed.png'; [IO.File]::WriteAllText($bad,'not an image')
Reject { Test-GsgImage $bad 'System' } 'damaged|supported'
$bmp=Join-Path $work 'wrong.png'; $image=[Drawing.Bitmap]::new(700,360)
try { $image.Save($bmp,[Drawing.Imaging.ImageFormat]::Bmp) } finally { $image.Dispose() }
Reject { Test-GsgImage $bmp 'System' } 'actual image format'
$broken=Join-Path $work 'truncated.png'; $bytes=[IO.File]::ReadAllBytes($art.System); [IO.File]::WriteAllBytes($broken,$bytes[0..($bytes.Length-8)])
Reject { Test-GsgImage $broken 'System' } 'incomplete|damaged'
$indexed=Join-Path $work 'indexed.png'; $image=[Drawing.Bitmap]::new(700,360,[Drawing.Imaging.PixelFormat]::Format8bppIndexed)
try { $image.Save($indexed,[Drawing.Imaging.ImageFormat]::Png) } finally { $image.Dispose() }
Reject { Test-GsgImage $indexed 'System' } 'RGB.*indexed'
$jpeg=Join-Path $work 'cover.jpg'; $image=[Drawing.Bitmap]::new(330,435,[Drawing.Imaging.PixelFormat]::Format24bppRgb)
try { $image.Save($jpeg,[Drawing.Imaging.ImageFormat]::Jpeg) } finally { $image.Dispose() }
$null=Test-GsgImage $jpeg 'Cover'
$renamed=Join-Path $work 'renamed-cover.png'; [IO.File]::Copy($jpeg,$renamed)
Reject { Test-GsgImage $renamed 'Cover' } 'actual image format'
$crc=Join-Path $work 'crc.png'; $crcBytes=[IO.File]::ReadAllBytes($art.System); $crcBytes[29]=$crcBytes[29] -bxor 1; [IO.File]::WriteAllBytes($crc,$crcBytes)
Reject { Test-GsgImage $crc 'System' } 'damaged'
$before=(Get-FileHash -LiteralPath (Join-Path $card 'start_local_sd_custom.sh')).Hash
$plan=Install-GsgPackage $package $card -Artwork $art -CheckOnly
Assert ($plan.Changes -gt 10 -and $plan.Replacements -eq 2) 'Preflight must describe registration, game and artwork.'
Assert (-not (Test-Path -LiteralPath (Join-Path $card 'bin/super-flippin-duper-qb64'))) 'Preflight must not write game files.'
Reject { Install-GsgPackage $package $card -Artwork $art } 'allow replacements'
$result=Install-GsgPackage $package $card -Artwork $art -Replace
Assert (Test-Path -LiteralPath (Join-Path $result.Backup 'originals/start_local_sd_custom.sh')) 'Must back up original hook.'
Assert ((Get-FileHash -LiteralPath (Join-Path $result.Backup 'originals/start_local_sd_custom.sh')).Hash -eq $before) 'Backup must be byte-exact.'
Assert ([IO.File]::ReadAllText((Join-Path $card 'bin/other-system/save.dat')) -eq 'other game save') 'Other games must remain intact.'
Assert ((Get-FileHash -LiteralPath (Join-Path $card 'bin/super-flippin-duper-qb64/go-menu.sh')).Hash -eq (Get-FileHash -LiteralPath (Join-Path $PSScriptRoot '../go-menu.sh')).Hash) 'Shared hook must come from the installer.'
Assert ((Install-GsgPackage $package $card -Artwork $art -CheckOnly).Changes -eq 0) 'Same install must be idempotent.'
$installed=Join-Path $card 'bin/super-flippin-duper-qb64/my-game'
Write-GsgUtf8 (Join-Path $installed 'assets/highscores.dat') 'player save'
Write-GsgUtf8 (Join-Path $game 'My Game') 'version two'
[IO.File]::Delete((Join-Path $game 'assets/old.dat'))
Write-GsgUtf8 (Join-Path $game 'assets/new.dat') 'new asset'
$update=Join-Path $work 'update.zip'; [IO.Compression.ZipFile]::CreateFromDirectory($game,$update)
$null=Install-GsgPackage $update $card -Replace
Assert ([IO.File]::ReadAllText((Join-Path $installed 'assets/highscores.dat')) -eq 'player save') 'Unknown saves must survive an update.'
Assert (-not (Test-Path -LiteralPath (Join-Path $installed 'assets/old.dat'))) 'Unmodified obsolete package assets must be removed.'
Assert (Test-Path -LiteralPath (Join-Path $installed 'assets/new.dat')) 'New assets must be installed.'
Assert (([IO.File]::ReadAllText((Join-Path $card 'start_local_sd_custom.sh')) -split [regex]::Escape('. /sdcard/bin/super-flippin-duper-qb64/go-menu.sh')).Count -eq 2) 'Hook must not be duplicated.'
Assert (Test-Path -LiteralPath (Join-Path $card "Games/$script:GsgSystem/boxart/My Game.png")) 'Cleared optional artwork keeps the existing card image.'
$coverArt=@{ Cover=$jpeg }; $null=Install-GsgPackage $update $card -Artwork $coverArt -Replace
Assert (Test-Path -LiteralPath (Join-Path $card "Games/$script:GsgSystem/boxart/My Game.jpg")) 'JPEG replacement must be installed.'
Assert (-not (Test-Path -LiteralPath (Join-Path $card "Games/$script:GsgSystem/boxart/My Game.png"))) 'A stale PNG must not shadow a replacement JPEG.'
Write-GsgUtf8 (Join-Path $card 'bin/AGSG_CCF_FE/launcher_options.txt') 'theme=default'
Reject { Install-GsgPackage $update $card -Artwork $art -CheckOnly } 'selects.*default'
Write-GsgUtf8 (Join-Path $card 'bin/AGSG_CCF_FE/launcher_options.txt') 'theme=GSG'
# A failed write after earlier mutations must roll those earlier writes back.
Write-GsgUtf8 (Join-Path $game 'My Game') 'version three'
Write-GsgUtf8 (Join-Path $game 'assets/new.dat') 'changed asset'
Write-GsgUtf8 (Join-Path $game 'launch.sh') 'changed launch'
$failed=Join-Path $work 'failed.zip'; [IO.Compression.ZipFile]::CreateFromDirectory($game,$failed)
$oldHashes=@{}; foreach ($file in Get-ChildItem -LiteralPath $installed -Recurse -File) { $oldHashes[$file.FullName]=(Get-FileHash -LiteralPath $file.FullName).Hash }
$locked=[IO.File]::Open((Join-Path $installed 'launch.sh'),[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::Read)
try { Reject { Install-GsgPackage $failed $card -Replace } 'changed files were restored' } finally { $locked.Dispose() }
foreach ($file in $oldHashes.Keys) { Assert ((Get-FileHash -LiteralPath $file).Hash -eq $oldHashes[$file]) "Rollback changed $file" }
$malicious=Join-Path $work 'unsafe.zip'; $zip=[IO.Compression.ZipFile]::Open($malicious,[IO.Compression.ZipArchiveMode]::Create)
try { $null=$zip.CreateEntry('../outside.txt') } finally { $zip.Dispose() }
Reject { Install-GsgPackage $malicious $card -CheckOnly } 'Unsafe'
# Junctions must not redirect any SD-card writes outside its selected root.
$link=Join-Path $card 'redirect'; $outside=Join-Path $work 'outside'; $null=[IO.Directory]::CreateDirectory($outside)
$created=$false
try { $null=New-Item -ItemType Junction -Path $link -Target $outside; $created=$true }
catch { Write-Output 'Junction fixture skipped: this Windows environment denies creating junctions.' }
if ($created) { Reject { Get-GsgSafePath $card 'redirect/file' } 'Linked'; [IO.Directory]::Delete($link) }
$decorated=Add-GsgPackageArtwork $update $art $work
$zip=[IO.Compression.ZipFile]::OpenRead($decorated)
try { Assert ($null -ne $zip.GetEntry('MENU IMAGES.txt') -and $null -ne $zip.GetEntry('artwork/System.png')) 'Manual ZIP must include images and directions.' } finally { $zip.Dispose() }
$bundle=Join-Path $work 'share game.zip'
New-GsgGameBundle $decorated $art $bundle ([IO.Path]::GetFullPath($Executable))
$extracted=Join-Path $work 'shared'; [IO.Compression.ZipFile]::ExtractToDirectory($bundle,$extracted)
Assert (Test-Path -LiteralPath (Join-Path $extracted 'Install game.exe')) 'Bundle must include a standalone installer EXE.'
Assert (-not (Test-Path -LiteralPath (Join-Path $extracted 'compiler'))) 'Game recipients must not need the compiler.'
$start=[Diagnostics.ProcessStartInfo]::new((Join-Path $extracted 'Install game.exe'),'--self-test'); $start.UseShellExecute=$false; $start.CreateNoWindow=$true; $start.RedirectStandardOutput=$true; $start.RedirectStandardError=$true
$process=[Diagnostics.Process]::Start($start)
try { $stdout=$process.StandardOutput.ReadToEndAsync(); $stderr=$process.StandardError.ReadToEndAsync(); Assert ($process.WaitForExit(20000)) 'Installer UI test timed out.'; Assert ($process.ExitCode -eq 0 -and $stdout.Result -match 'Installer UI checks passed') "Installer failed: $($stdout.Result) $($stderr.Result)" } finally { $process.Dispose() }
Write-Output "GSG delivery tests passed: image rules, card validation, safe paths, registration, backups, repeat install, save preservation, update cleanup, rollback, manual artwork ZIP and standalone installer. Fixtures: $work"
