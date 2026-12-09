# Shared by the compiler and the standalone game installer. No WSL required.
Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem
if (-not ('SfdEncodedImage' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
public static class SfdEncodedImage {
    public static string Check(byte[] b, bool png) {
        if (png) {
            if (b.Length < 33 || b[24] != 8 || (b[25] != 2 && b[25] != 6))
                return "Export in RGB (24-bit) or RGBA (32-bit), not indexed, grayscale or CMYK color.";
            int p = 8; bool ended = false;
            while (p < b.Length) {
                if (b.Length-p < 12) return "The PNG is incomplete. Export a fresh PNG.";
                long n = ((long)b[p]<<24)|((long)b[p+1]<<16)|((long)b[p+2]<<8)|b[p+3];
                if (n > b.Length-p-12) return "The PNG is incomplete. Export a fresh PNG.";
                uint crc = 0xffffffff;
                for (int k=p+4; k<p+8+(int)n; k++) {
                    crc ^= b[k];
                    for (int bit=0; bit<8; bit++) crc = (crc>>1) ^ ((crc&1)!=0 ? 0xedb88320u : 0u);
                }
                int c=p+8+(int)n;
                uint stored=((uint)b[c]<<24)|((uint)b[c+1]<<16)|((uint)b[c+2]<<8)|b[c+3];
                if ((crc^0xffffffff) != stored) return "The PNG has a damaged chunk checksum. Export a fresh PNG.";
                ended = b[p+4]==73 && b[p+5]==69 && b[p+6]==78 && b[p+7]==68;
                p += 12+(int)n;
                if (ended) break;
            }
            if (!ended || p != b.Length) return "The PNG is incomplete or has trailing data. Export a fresh PNG.";
        } else {
            int p=2;
            while (p+4<b.Length && b[p]==255) {
                int marker=b[p+1];
                if (marker==218) break;
                int n=(b[p+2]<<8)|b[p+3];
                if (n<2 || p+2+n>b.Length) return "The JPEG is incomplete. Export a fresh JPEG.";
                if ((marker>=192 && marker<=195) || (marker>=197 && marker<=199) || (marker>=201 && marker<=203) || (marker>=205 && marker<=207)) {
                    if (n<8 || b[p+4]!=8 || b[p+9]!=3) return "Export the JPEG in RGB color, not grayscale or CMYK.";
                    break;
                }
                p+=n+2;
            }
            if (b.Length<4 || b[b.Length-2]!=255 || b[b.Length-1]!=217) return "The JPEG is incomplete or has trailing data. Export a fresh JPEG.";
        }
        return null;
    }
}
'@
}
$script:GsgSystem = 'Super Flippin Duper QB64'
function Get-GsgHash([string]$Path) {
    $stream=[IO.File]::OpenRead($Path); $sha=[Security.Cryptography.SHA256]::Create()
    try { [BitConverter]::ToString($sha.ComputeHash($stream)).Replace('-','') }
    finally { $sha.Dispose(); $stream.Dispose() }
}
$script:GsgArtSpecs = @(
    [pscustomobject]@{ Key='Cover'; Label='Game box cover'; Width=330; Height=435; Format='PNG or JPEG'; Folder='boxart'; System=$false },
    [pscustomobject]@{ Key='Screenshot'; Label='Game screenshot'; Width=324; Height=243; Format='PNG'; Folder='screenshots'; System=$false },
    [pscustomobject]@{ Key='Marquee'; Label='Game marquee'; Width=410; Height=102; Format='PNG'; Folder='marquees'; System=$false },
    [pscustomobject]@{ Key='System'; Label='SFDQB64 carousel'; Width=700; Height=360; Format='PNG'; Folder='systems'; System=$true },
    [pscustomobject]@{ Key='Logo'; Label='SFDQB64 logo'; Width=550; Height=130; Format='PNG'; Folder='logos'; System=$true },
    [pscustomobject]@{ Key='Background'; Label='SFDQB64 background'; Width=1024; Height=600; Format='PNG'; Folder='bg'; System=$true }
)
function Test-GsgImage([string]$Path, [string]$Slot) {
    $spec = $script:GsgArtSpecs | Where-Object Key -eq $Slot
    if (-not $spec) { throw "Unknown image slot: $Slot" }
    $requirement = "$($spec.Label) requires $($spec.Width) x $($spec.Height) pixels, $($spec.Format)."
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw "$requirement The selected file is missing. Choose it again." }
    if ((Get-Item -LiteralPath $Path).Length -gt 16MB) { throw "$requirement The file exceeds 16 MB. Export a smaller image file at the required dimensions." }
    $stream = $null; $picture = $null; $decoded = $null
    try {
        $stream = [IO.File]::OpenRead($Path)
        try { $picture = [Drawing.Image]::FromStream($stream, $true, $true) }
        catch { throw "$requirement This file is damaged or is not a supported image. Export a new PNG/JPEG from your image editor; renaming the extension does not convert it." }
        $png = $picture.RawFormat.Guid -eq [Drawing.Imaging.ImageFormat]::Png.Guid
        $jpeg = $picture.RawFormat.Guid -eq [Drawing.Imaging.ImageFormat]::Jpeg.Guid
        $extension = [IO.Path]::GetExtension($Path).ToLowerInvariant()
        if ((-not $png -and -not ($jpeg -and $Slot -eq 'Cover')) -or
            ($png -and $extension -ne '.png') -or ($jpeg -and $extension -notin @('.jpg', '.jpeg'))) {
            throw "$requirement The actual image format and filename must match. Export as $($spec.Format); do not just rename the file."
        }
        if ($picture.Width -ne $spec.Width -or $picture.Height -ne $spec.Height) {
            throw "$requirement Your image is $($picture.Width) x $($picture.Height). Resize or crop it to exactly $($spec.Width) x $($spec.Height), then choose it again."
        }
        $encodedError=[SfdEncodedImage]::Check([IO.File]::ReadAllBytes($Path),$png)
        if ($encodedError) { throw "$requirement $encodedError" }
        if ($picture.PixelFormat -notin @([Drawing.Imaging.PixelFormat]::Format24bppRgb, [Drawing.Imaging.PixelFormat]::Format32bppArgb, [Drawing.Imaging.PixelFormat]::Format32bppRgb)) {
            throw "$requirement Export in RGB (24-bit) or RGBA (32-bit), not indexed, grayscale or CMYK color."
        }
        # Force pixel decoding while the stream is open, not just header inspection.
        try { $decoded = [Drawing.Bitmap]::new($picture); $null = $decoded.GetPixel($spec.Width - 1, $spec.Height - 1) }
        catch { throw "$requirement Image pixels could not be decoded. Export a fresh copy from your image editor." }
        if ($png) {
            $tail = New-Object byte[] 12
            $null = $stream.Seek(-12, [IO.SeekOrigin]::End); $null = $stream.Read($tail, 0, 12)
            if ([BitConverter]::ToString($tail) -ne '00-00-00-00-49-45-4E-44-AE-42-60-82') { throw "$requirement The PNG is incomplete or has trailing data. Export a fresh PNG." }
        }
        [pscustomobject]@{ Path=[IO.Path]::GetFullPath($Path); Extension=$(if ($png) { '.png' } else { '.jpg' }); Width=$spec.Width; Height=$spec.Height }
    } finally {
        if ($decoded) { $decoded.Dispose() }; if ($picture) { $picture.Dispose() }; if ($stream) { $stream.Dispose() }
    }
}
function Get-GsgSafePath([string]$Root, [string]$Relative) {
    $base = [IO.Path]::GetFullPath($Root).TrimEnd('\','/') + '\'
    if (-not $Relative -or [IO.Path]::IsPathRooted($Relative) -or $Relative -match '(^|[/\\])\.\.?([/\\]|$)|:') { throw "Unsafe relative path: $Relative" }
    foreach ($part in ($Relative -split '[/\\]')) {
        if (-not $part -or $part -match '[<>:"|?*\x00-\x1f]' -or $part -ne $part.TrimEnd(' ', '.') -or $part -match '^(CON|PRN|AUX|NUL|COM[0-9]|LPT[0-9])(\.|$)') { throw "Unsupported filename: $Relative" }
    }
    $full = [IO.Path]::GetFullPath((Join-Path $base $Relative))
    if (-not $full.StartsWith($base, [StringComparison]::OrdinalIgnoreCase)) { throw "Path leaves the selected folder: $Relative" }
    $item = $full
    while ($item) {
        if ((Test-Path -LiteralPath $item) -and ((Get-Item -LiteralPath $item -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw "Linked folders/files are not supported: $item" }
        $parent = Split-Path -Parent $item
        if ($parent -eq $item) { break }; $item = $parent
    }
    return $full
}
function Get-GsgCard([string]$Path) {
    if (-not $Path -or -not (Test-Path -LiteralPath $Path -PathType Container)) { throw 'Choose the SD-card root, for example E:\, containing Games and bin.' }
    $root = [IO.Path]::GetFullPath($Path)
    foreach ($relative in @('Games', 'bin/AGSG_CCF_FE/extensions_cfg.txt', 'bin/AGSG_CCF_FE/launcher', 'start_local_sd.sh')) {
        if (-not (Test-Path -LiteralPath (Get-GsgSafePath $root $relative))) { throw "This is not a prepared GSG community SD card: missing $relative. Select the card root (for example E:\). A blank card needs community firmware installed first." }
    }
    if ([IO.File]::ReadAllText((Join-Path $root 'start_local_sd.sh')) -notmatch 'start_local_sd_custom\.sh') { throw 'This card does not load start_local_sd_custom.sh. Update its community firmware before installing QB64 games.' }
    $theme = 'default'
    $options = Get-GsgSafePath $root 'bin/AGSG_CCF_FE/launcher_options.txt'
    if (Test-Path -LiteralPath $options) {
        $m = [regex]::Match([IO.File]::ReadAllText($options), '(?m)^theme=([^\r\n]+)')
        if ($m.Success) { $theme = $m.Groups[1].Value.Trim() }
    }
    [pscustomobject]@{ Root=$root; Theme=$theme }
}
function Expand-GsgPackage([string]$Package, [string]$Destination) {
    $archive = [IO.Compression.ZipFile]::OpenRead($Package)
    try {
        $seen = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
        $total = 0L
        foreach ($entry in $archive.Entries) {
            if ($entry.FullName.EndsWith('/')) { continue }
            $null = Get-GsgSafePath $Destination $entry.FullName
            if (-not $seen.Add($entry.FullName.Replace('\','/'))) { throw "Duplicate ZIP path: $($entry.FullName)" }
            if (($entry.ExternalAttributes -shr 16 -band 0xF000) -eq 0xA000) { throw 'Linked files are not supported in game packages.' }
            $total += $entry.Length
            if ($total -gt 4GB -or $entry.Length -gt 2GB -or $seen.Count -gt 20000) { throw 'Game package is too large (4 GB total, 2 GB per file, 20,000 files maximum).' }
        }
        foreach ($entry in $archive.Entries) {
            if ($entry.FullName.EndsWith('/')) { continue }
            $target = Get-GsgSafePath $Destination $entry.FullName
            $null = [IO.Directory]::CreateDirectory((Split-Path -Parent $target))
            [IO.Compression.ZipFileExtensions]::ExtractToFile($entry, $target)
        }
    } finally { $archive.Dispose() }
    $entries = @(Get-ChildItem -LiteralPath $Destination -Filter '*.qb64' -File)
    if ($entries.Count -ne 1) { throw 'The game ZIP must contain exactly one .qb64 menu entry at its root.' }
    $id = [IO.File]::ReadAllText($entries[0].FullName).Trim()
    if ($id -notmatch '^[a-zA-Z0-9_-]{1,160}$' -or $id -in @('go-menu', 'backups')) { throw 'The game package has an invalid install-folder ID.' }
    foreach ($required in @('launch.sh','go-display','go-menu.sh','licenses')) {
        if (-not (Test-Path -LiteralPath (Join-Path $Destination $required))) { throw "The game package is incomplete: missing $required." }
    }
    # Shared hooks always come from this installer, never from an imported game.
    [pscustomobject]@{ Id=$id; Menu=$entries[0].Name; Name=$entries[0].BaseName; Folder=$Destination }
}
function Write-GsgUtf8([string]$Path, [string]$Text) {
    $null = [IO.Directory]::CreateDirectory((Split-Path -Parent $Path))
    [IO.File]::WriteAllText($Path, $Text, [Text.UTF8Encoding]::new($false))
}
function Add-GsgLine([string]$Original, [string]$Line) {
    if (@($Original -split '\r?\n' | Where-Object { $_.Trim() -eq $Line }).Count) { return $Original }
    return $Original.TrimEnd("`r","`n") + "`n" + $Line + "`n"
}
function Install-GsgPackage {
    param([string]$Package, [string]$Card, $Artwork=@{}, [switch]$Replace, [switch]$CheckOnly, [scriptblock]$Progress)
    $cardInfo = Get-GsgCard $Card
    $temp = Join-Path ([IO.Path]::GetTempPath()) ('sfd-install-' + [Guid]::NewGuid().ToString('N'))
    $null = [IO.Directory]::CreateDirectory($temp)
    $lock = $null; $backup = $null
    $applied = [Collections.Generic.List[object]]::new()
    try {
        if (-not $CheckOnly) {
            $lockPath = Get-GsgSafePath $Card '.sfd-install.lock'
            try { $lock = [IO.File]::Open($lockPath, [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None) }
            catch { throw 'The card is read-only, disconnected, or another installation is running. Check the SD adapter lock and try again.' }
        }
        $game = Expand-GsgPackage $Package (Join-Path $temp 'game')
        $runtime = 'bin/super-flippin-duper-qb64'
        $gameRoot = "$runtime/$($game.Id)"
        $menuRoot = "Games/$script:GsgSystem"
        $manifestRelative = "$gameRoot/.sfd-installed.json"
        $manifestPath = Get-GsgSafePath $Card $manifestRelative
        $previous = $null
        if (Test-Path -LiteralPath $manifestPath) {
            $previous = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
            if ($previous.Id -ne $game.Id -or $previous.Menu -cne $game.Menu) { throw 'A different game already uses this install ID. Choose a distinct game name.' }
        } elseif (Test-Path -LiteralPath (Get-GsgSafePath $Card $gameRoot)) {
            $legacyMenu=Get-GsgSafePath $Card "$menuRoot/$($game.Menu)"
            if (-not (Test-Path -LiteralPath $legacyMenu -PathType Leaf) -or [IO.File]::ReadAllText($legacyMenu).Trim() -ne $game.Id -or
                -not (Test-Path -LiteralPath (Get-GsgSafePath $Card "$gameRoot/launch.sh") -PathType Leaf) -or
                -not (Test-Path -LiteralPath (Get-GsgSafePath $Card "$gameRoot/go-display") -PathType Leaf)) {
                throw "Another folder already uses $gameRoot without a matching game menu entry. Choose a different game name, or back up and move that folder off the card first."
            }
        }
        $files = @{}; $hashes = @{}
        foreach ($file in Get-ChildItem -LiteralPath $game.Folder -Recurse -File) {
            $relative = $file.FullName.Substring($game.Folder.Length).TrimStart('\','/').Replace('\','/')
            if ($relative -eq '.sfd-installed.json') { throw 'The game ZIP contains a reserved installer file.' }
            $files["$gameRoot/$relative"] = $file.FullName
            $hashes[$relative] = Get-GsgHash $file.FullName
        }
        $files["$runtime/go-menu.sh"] = Join-Path $PSScriptRoot 'go-menu.sh'
        if (-not (Test-Path -LiteralPath $files["$runtime/go-menu.sh"])) { throw 'Installer support file go-menu.sh is missing. Extract the entire bundle again.' }
        $files["$menuRoot/$($game.Menu)"] = Join-Path $game.Folder $game.Menu
        foreach ($spec in $script:GsgArtSpecs) {
            $path = $Artwork.($spec.Key)
            if (-not $path) { continue }
            $valid = Test-GsgImage $path $spec.Key
            if ($spec.System) {
                if ($cardInfo.Theme -ne 'GSG') { throw "System artwork uses the GSG theme. This card selects '$($cardInfo.Theme)'. Select GSG in the handheld's theme settings, or clear the three system image slots and try again." }
                $relative = "bin/AGSG_CCF_FE/themes/GSG/$($spec.Folder)/$script:GsgSystem.png"
            } else { $relative = "$menuRoot/$($spec.Folder)/$($game.Name)$($valid.Extension)" }
            $files[$relative] = $valid.Path
            if ($spec.Key -eq 'Cover') {
                foreach ($ext in @('.png','.jpg','.jpeg')) {
                    if ($ext -ne $valid.Extension) { $files["$menuRoot/boxart/$($game.Name)$ext"] = $null }
                }
            }
        }
        foreach ($config in @(
            @{ Path='start_local_sd_custom.sh'; Line='. /sdcard/bin/super-flippin-duper-qb64/go-menu.sh' },
            @{ Path='bin/AGSG_CCF_FE/extensions_cfg.txt'; Line='Super Flippin Duper QB64:qb64' }
        )) {
            $target = Get-GsgSafePath $Card $config.Path
            $original = if (Test-Path -LiteralPath $target) { [IO.File]::ReadAllText($target) } else { '' }
            if ($config.Path -like '*extensions*' -and $original -match '(?m)^Super Flippin Duper QB64:(?!qb64\s*$)') { throw 'The card has a conflicting SFDQB64 extension mapping. Set its line in extensions_cfg.txt to Super Flippin Duper QB64:qb64.' }
            $staged = Join-Path $temp $config.Path
            Write-GsgUtf8 $staged (Add-GsgLine $original $config.Line)
            $files[$config.Path] = $staged
        }
        if ($previous) {
            foreach ($property in $previous.Files.PSObject.Properties) {
                if ($hashes.ContainsKey($property.Name)) { continue }
                $relative = "$gameRoot/$($property.Name)"; $old = Get-GsgSafePath $Card $relative
                # Remove obsolete, unmodified package files. Keep saves and edited files.
                if ((Test-Path -LiteralPath $old -PathType Leaf) -and (Get-GsgHash $old) -eq $property.Value) { $files[$relative] = $null }
            }
        }
        $manifest = Join-Path $temp 'installed.json'
        Write-GsgUtf8 $manifest (@{ Id=$game.Id; Menu=$game.Menu; Files=$hashes } | ConvertTo-Json -Depth 5)
        $files[$manifestRelative] = $manifest
        $changes = @(); $bytes = 16MB
        foreach ($relative in ($files.Keys | Sort-Object)) {
            $target = Get-GsgSafePath $Card $relative; $sourceFile = $files[$relative]
            if (Test-Path -LiteralPath $target -PathType Container) { throw "A folder blocks the install file: $relative" }
            $exists = Test-Path -LiteralPath $target -PathType Leaf
            if (-not $sourceFile -and -not $exists) { continue }
            if ($sourceFile -and $exists -and (Get-GsgHash $sourceFile) -eq (Get-GsgHash $target)) { continue }
            if ($exists) { $bytes += (Get-Item -LiteralPath $target).Length }
            if ($sourceFile) { $bytes += 2 * (Get-Item -LiteralPath $sourceFile).Length }
            $changes += [pscustomobject]@{ Relative=$relative; Target=$target; Source=$sourceFile; Existed=$exists }
        }
        $drive = [IO.DriveInfo]::new([IO.Path]::GetPathRoot($cardInfo.Root))
        if ($drive.AvailableFreeSpace -lt $bytes) { throw ('The selected card needs {0:N0} MB free for this install and its backup. Free some space and try again.' -f ($bytes / 1MB)) }
        $replacements = @($changes | Where-Object Existed).Count
        $summary = [pscustomobject]@{ Game=$game.Name; Card=$cardInfo.Root; Changes=$changes.Count; Replacements=$replacements; RequiredBytes=$bytes; Backup=$null }
        if ($CheckOnly) { return $summary }
        if ($replacements -gt 0 -and -not $Replace) { throw 'This install updates existing files. Review the install summary and allow replacements; originals are backed up automatically.' }
        if ($changes.Count -eq 0) { return $summary }
        $backup = Get-GsgSafePath $Card ('SFDQB64 Backups/' + [DateTime]::Now.ToString('yyyyMMdd-HHmmss') + '-' + [Guid]::NewGuid().ToString('N').Substring(0,8))
        $null = [IO.Directory]::CreateDirectory($backup)
        Write-GsgUtf8 (Join-Path $backup 'RESTORE.txt') "Original files are in originals/. To restore, close the app and copy them back to the same paths at the card root. changes.json lists every changed path; entries with Existed=false were newly installed and can be removed. Keep game saves you want before restoring."
        Write-GsgUtf8 (Join-Path $backup 'changes.json') ($changes | Select-Object Relative,Existed | ConvertTo-Json)
        # Complete all backups and stage all incoming files before replacing any originals.
        $completed=0
        foreach ($change in $changes) {
            if ($change.Existed) {
                $saved = Get-GsgSafePath $backup ('originals/' + $change.Relative)
                $null = [IO.Directory]::CreateDirectory((Split-Path -Parent $saved)); [IO.File]::Copy($change.Target,$saved)
            }
            if ($change.Source) {
                $staged = Get-GsgSafePath $backup ('incoming/' + $change.Relative)
                $null = [IO.Directory]::CreateDirectory((Split-Path -Parent $staged)); [IO.File]::Copy($change.Source,$staged)
            }
            $completed++
            if ($Progress) { & $Progress ([int](50*$completed/$changes.Count)) 'Backing up and staging files' }
        }
        $completed=0
        foreach ($change in $changes) {
            $null = Get-GsgSafePath $Card $change.Relative
            $null = [IO.Directory]::CreateDirectory((Split-Path -Parent $change.Target))
            if ($change.Source) {
                $incoming = Get-GsgSafePath $backup ('incoming/' + $change.Relative)
                # Open before recording the mutation so a sharing violation does not
                # prevent recovery of earlier changes to other files.
                $destinationStream=[IO.File]::Open($change.Target,[IO.FileMode]::OpenOrCreate,[IO.FileAccess]::Write,[IO.FileShare]::None)
                $applied.Add($change)
                try {
                    $destinationStream.SetLength(0); $incomingStream=[IO.File]::OpenRead($incoming)
                    try { $incomingStream.CopyTo($destinationStream); $destinationStream.Flush($true) }
                    finally { $incomingStream.Dispose() }
                } finally { $destinationStream.Dispose() }
                if ((Get-GsgHash $incoming) -ne (Get-GsgHash $change.Target)) { throw "Verification failed for $($change.Relative)." }
            } else { [IO.File]::Delete($change.Target); $applied.Add($change) }
            $completed++
            if ($Progress) { & $Progress (50+[int](50*$completed/$changes.Count)) 'Installing and verifying files' }
        }
        $summary.Backup = $backup
        return $summary
    } catch {
        $errorMessage = $_.Exception.Message; $rollbackFailed = $false
        for ($i=$applied.Count-1; $i -ge 0; $i--) {
            $change = $applied[$i]
            try {
                if ($change.Existed) { [IO.File]::Copy((Join-Path $backup ('originals/' + $change.Relative)), $change.Target, $true) }
                else { [IO.File]::Delete($change.Target) }
            } catch { $rollbackFailed = $true }
        }
        if ($rollbackFailed) { throw "$errorMessage Automatic restore could not finish (card disconnected or unwritable). Reconnect it and restore originals from $backup. Do not use the card until restored." }
        if ($applied.Count) { throw "$errorMessage The changed files were restored. Backup: $backup" }
        throw
    } finally {
        if ($lock) { $lock.Dispose() }
        # This unique temporary folder is created by this invocation, never user input.
        if ([IO.Path]::GetFullPath($temp).StartsWith([IO.Path]::GetFullPath([IO.Path]::GetTempPath()), [StringComparison]::OrdinalIgnoreCase)) { Remove-Item -LiteralPath $temp -Recurse -Force }
    }
}
