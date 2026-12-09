. (Join-Path $PSScriptRoot 'gsg-tools.ps1')
function Add-GsgPackageArtwork([string]$Package, $Artwork, [string]$Folder) {
    $selected = @($script:GsgArtSpecs | Where-Object { $Artwork.($_.Key) })
    if (-not $selected.Count) { return $Package }
    $output = Join-Path $Folder 'game-with-images.zip'
    [IO.File]::Copy($Package,$output,$true)
    $zip=[IO.Compression.ZipFile]::Open($output,[IO.Compression.ZipArchiveMode]::Update)
    try {
        $manifest=@{}
        $guide="Optional menu images (width x height in pixels)`nCopy these from artwork/ to the paths below after following INSTALL.txt.`nUse the .qb64 menu filename without its extension as GAME below.`nSystem images use the GSG theme. Existing card images should be backed up first.`n`n"
        foreach ($spec in $selected) {
            $valid=Test-GsgImage $Artwork.($spec.Key) $spec.Key
            $relative="artwork/$($spec.Key)$($valid.Extension)"
            if ($zip.GetEntry($relative)) { throw "Game package contains a reserved artwork path: $relative" }
            $null=[IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip,$valid.Path,$relative)
            $manifest[$spec.Key]=$relative
            $destination=if ($spec.System) { "bin/AGSG_CCF_FE/themes/GSG/$($spec.Folder)/$script:GsgSystem.png" } else { "Games/$script:GsgSystem/$($spec.Folder)/GAME$($valid.Extension)" }
            $guide += "$relative -> $destination`n"
        }
        foreach ($name in @('sfd-artwork.json','MENU IMAGES.txt')) {
            if ($zip.GetEntry($name)) { throw "Game package contains a reserved file: $name" }
            $entry=$zip.CreateEntry($name); $writer=[IO.StreamWriter]::new($entry.Open(),[Text.UTF8Encoding]::new($false))
            try { if ($name -eq 'sfd-artwork.json') { $writer.Write(($manifest | ConvertTo-Json)) } else { $writer.Write($guide) } }
            finally { $writer.Dispose() }
        }
    } finally { $zip.Dispose() }
    return $output
}
function New-GsgGameBundle {
    param([string]$Package, $Artwork=@{}, [string]$Destination, [string]$Executable, [switch]$Overwrite)
    if (-not $Executable -or -not (Test-Path -LiteralPath $Executable -PathType Leaf)) { throw 'Build the desktop EXE first, then create a sharing bundle from the app.' }
    $stage = Join-Path ([IO.Path]::GetTempPath()) ('sfd-bundle-' + [Guid]::NewGuid().ToString('N'))
    $null = [IO.Directory]::CreateDirectory($stage)
    try {
        $null = Expand-GsgPackage $Package (Join-Path $stage 'validate')
        $payload = Join-Path $stage 'payload'; $null = [IO.Directory]::CreateDirectory($payload)
        [IO.File]::Copy($Executable,(Join-Path $payload 'Install game.exe'))
        [IO.File]::Copy($Package,(Join-Path $payload 'game.zip'))
        $art = @{}
        foreach ($spec in $script:GsgArtSpecs) {
            if (-not $Artwork.($spec.Key)) { continue }
            $valid = Test-GsgImage $Artwork.($spec.Key) $spec.Key
            $relative = "artwork/$($spec.Key)$($valid.Extension)"
            $target = Join-Path $payload $relative; $null = [IO.Directory]::CreateDirectory((Split-Path -Parent $target))
            [IO.File]::Copy($valid.Path,$target); $art[$spec.Key] = $relative
        }
        Write-GsgUtf8 (Join-Path $payload 'gsg-bundle.json') (@{ Version=1; Package='game.zip'; SHA256=(Get-GsgHash $Package); Artwork=$art } | ConvertTo-Json -Depth 4)
        Write-GsgUtf8 (Join-Path $payload 'START HERE.txt') @'
Install this game on a GameStation Go community SD card

1. Extract this entire ZIP to a folder on your Windows PC.
2. Insert your prepared GSG community-firmware SD card into the PC.
3. Double-click Install game.exe, choose the card root (for example E:\),
   review the destination and replacement count, then click Install.
4. After success, safely eject the card, put it back in the GSG and restart
   the community menu. Open Super Flippin Duper QB64 to play.

No compiler, WSL, Python, Internet or administrator permission is needed.
A blank card must be prepared with community firmware first. No card is formatted.
Existing files are backed up under SFDQB64 Backups on the card. Unknown save
files are kept. Back up saves before updating; game-specific save migrations
are the game author's responsibility. RESTORE.txt in each backup explains recovery.
System images use the GSG theme. Game images use the standard launcher canvases.
If system artwork is included, select the GSG theme on the handheld first.

The game and runtime license notices are inside game.zip under licenses/.
The game's author is responsible for permission to distribute their game/assets.
Test graphics, sound, controls, saves, exit and relaunch on your handheld.
'@
        $zip = Join-Path $stage 'bundle.zip'
        [IO.Compression.ZipFile]::CreateFromDirectory($payload,$zip)
        Export-ConsolePackage -Package $zip -Destination $Destination -Overwrite:$Overwrite
    } finally {
        if ([IO.Path]::GetFullPath($stage).StartsWith([IO.Path]::GetFullPath([IO.Path]::GetTempPath()), [StringComparison]::OrdinalIgnoreCase)) { Remove-Item -LiteralPath $stage -Recurse -Force }
    }
}
function Export-SfdCompilerBundle([string]$Destination, [switch]$Overwrite) {
    if (-not $Destination -or [IO.Path]::GetExtension($Destination) -ine '.zip') { throw 'Choose an output ZIP for the compiler bundle.' }
    $Destination = [IO.Path]::GetFullPath($Destination)
    if (Test-Path -LiteralPath $Destination -PathType Container) { throw 'The compiler bundle destination must be a ZIP filename.' }
    if ((Test-Path -LiteralPath $Destination) -and -not $Overwrite) { throw 'The output already exists. Allow overwrite to replace it.' }
    $appFolder = Split-Path -Parent $env:SFD_QB64_EXE
    $inventory = Join-Path $appFolder 'distribution-files.json'
    if (-not (Test-Path -LiteralPath $inventory)) {
        # Developer checkout: use the same complete release builder as shipped releases.
        $packager = Join-Path $script:ConsoleRoot 'tools/console/package-desktop.ps1'
        if (-not (Test-Path -LiteralPath $packager)) { throw 'The distribution file list is missing. Extract the complete Windows release before sharing the compiler.' }
        $shareHost=Join-Path $script:ConsoleRoot ('.build/desktop/share-' + [Guid]::NewGuid().ToString('N') + '.exe')
        & "$env:SystemRoot/System32/WindowsPowerShell/v1.0/powershell.exe" -NoProfile -ExecutionPolicy Bypass -File $packager -Package -OutputExe $shareHost
        if ($LASTEXITCODE -ne 0) { throw 'Compiler bundle creation failed. See the build log.' }
        $release = Join-Path $script:ConsoleRoot 'dist/SuperFlippinDuperQB64-Windows.zip'
        if ([IO.Path]::GetFullPath($release) -ne [IO.Path]::GetFullPath($Destination)) { Export-ConsolePackage $release $Destination -Overwrite:$Overwrite }
        if ([IO.File]::Exists($shareHost)) { [IO.File]::Delete($shareHost) }
        return
    }
    $temporary = Join-Path (Split-Path -Parent $Destination) ('.sfd-share-' + [Guid]::NewGuid().ToString('N') + '.zip')
    try {
        $files = Get-Content -LiteralPath $inventory -Raw | ConvertFrom-Json
        if ($files -notcontains 'SuperFlippinDuperQB64.exe' -or $files -notcontains 'Source.zip' -or $files -notcontains 'compiler/tools/console/build.sh') { throw 'The compiler distribution list is incomplete. Extract a fresh release.' }
        $archive = [IO.Compression.ZipFile]::Open($temporary,[IO.Compression.ZipArchiveMode]::Create)
        try {
            foreach ($relative in ($files + 'distribution-files.json' | Select-Object -Unique)) {
                # Only ship the release's explicit inventory, never runtime caches or games.
                if ($relative -match '(^|/)(\.build|\.git|output|dist)(/|$)' -or $relative -match '\.(log|keystore)$') { throw "Generated/private content is not distributable: $relative" }
                $source = Get-GsgSafePath $appFolder $relative
                $null = [IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive,$source,('Super Flippin Duper QB64/' + $relative))
            }
        } finally { $archive.Dispose() }
        Export-ConsolePackage $temporary $Destination -Overwrite:$Overwrite
    } finally { if ([IO.File]::Exists($temporary)) { [IO.File]::Delete($temporary) } }
}
