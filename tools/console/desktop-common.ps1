# Shared by the Windows window, background builder and regression checks.
. (Join-Path $PSScriptRoot 'controller-mapping.ps1')
. (Join-Path $PSScriptRoot 'android-device.ps1')
. (Join-Path $PSScriptRoot 'dependencies.ps1')
$script:ConsoleRoot = if ($env:SFD_QB64_ROOT) { [IO.Path]::GetFullPath($env:SFD_QB64_ROOT) } else { [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..')) }
# Windows PowerShell's native argument marshalling mishandles quoted paths that
# end in a backslash. Keep application roots canonical before invoking WSL.
if ($script:ConsoleRoot.Length -gt [IO.Path]::GetPathRoot($script:ConsoleRoot).Length) {
    $script:ConsoleRoot = $script:ConsoleRoot.TrimEnd('\', '/')
}

function Get-ConsoleBuildLogPath {
    param([string]$RunFolder, [string]$Source, [string]$Target = 'go', [switch]$PrepareTools)
    $name = if ($PrepareTools) { 'prepare-tools' } else { [IO.Path]::GetFileNameWithoutExtension($Source) }
    $name = ($name -replace '[^\p{L}\p{Nd}_-]', '-').Trim('-')
    if (-not $name) { $name = 'game' }
    if ($name.Length -gt 60) { $name = $name.Substring(0, 60) }
    $targetName = $Target -replace '[^a-zA-Z0-9_-]', '-'
    $runName = Split-Path -Leaf $RunFolder
    Join-Path $RunFolder "$name-$targetName-$runName.log"
}

function Format-ConsoleBuildLogMessage {
    param([string]$Message, [TimeSpan]$Elapsed, [DateTimeOffset]$Timestamp = [DateTimeOffset]::Now)
    $culture = [Globalization.CultureInfo]::InvariantCulture
    $stamp = $Timestamp.ToString('yyyy-MM-ddTHH:mm:ss.fffzzz', $culture)
    $seconds = $Elapsed.TotalSeconds.ToString('F3', $culture)
    # Captured command failures can contain several lines. Timestamp each one.
    (($Message -split '\r\n|\n|\r' | ForEach-Object { "[$stamp +${seconds}s] $_" }) -join "`r`n")
}

function Add-ConsoleBuildLog([string]$Path, [string]$Message) {
    # Windows PowerShell 5.1 Add-Content excludes readers while appending. The
    # window tails this file during builds, so explicitly allow shared reads.
    $stream = [IO.File]::Open($Path, [IO.FileMode]::Append, [IO.FileAccess]::Write, [IO.FileShare]::ReadWrite)
    try {
        $writer = [IO.StreamWriter]::new($stream, [Text.UTF8Encoding]::new($true))
        try { $writer.WriteLine($Message) }
        finally { $writer.Dispose() }
    } finally { $stream.Dispose() }
}

$script:GoNameForbiddenCharacters = '[<>:"/\\|?*\x00-\x1f\x7f]'
$script:GoNameForbiddenMessage = 'Game names cannot contain < > : " / \ | ? * or control characters.'

function Get-GoGameNameError([string]$Name) {
    if (-not $Name -or $Name -cne $Name.Trim() -or $Name.EndsWith('.')) {
        return 'Enter a game name without leading or trailing whitespace or a trailing dot.'
    }
    if ($Name -match $script:GoNameForbiddenCharacters) { return $script:GoNameForbiddenMessage }
    if ([Text.Encoding]::UTF8.GetByteCount($Name) -gt 255) { return 'The game name is too long for a filename.' }
    $device = ($Name -split '\.', 2)[0].TrimEnd(' ')
    if ($device -match '^(?:CON|CONIN\$|CONOUT\$|PRN|AUX|NUL|(?:COM|LPT)[0-9\u00b9\u00b2\u00b3])$' -or
        $Name -in @('assets', 'licenses', 'launch.sh', 'go-menu.sh', 'go-display', 'install.txt',
                    'elf.txt', 'last-run.log', 'game-station-go.zip', '.qb64-build.json',
                    'artwork', 'sfd-artwork.json', 'menu images.txt', '.sfd-installed.json')) {
        return "The game name '$Name' is reserved. Choose a different name."
    }
}

function Get-DefaultGoGameName([string]$SourceName) {
    if (Get-GoGameNameError $SourceName) { return 'game' }
    return $SourceName
}

function Get-ConsoleBuildPlan {
    param([string]$Source, [ValidateSet('go', 'iircade', 'chromecast')][string]$Target = 'go', [string]$Assets,
          [string]$OutputFile, [switch]$RequireOutput, [switch]$Overwrite, [string]$Name,
          [ValidateSet('package','sd','bundle','device')][string]$Delivery='package', [string]$SdCard, $Artwork=@{}, $Controls=$null, [string]$Device)
    if (-not $Source -or -not (Test-Path -LiteralPath $Source -PathType Leaf) -or
        [IO.Path]::GetExtension($Source) -ine '.bas') {
        throw 'Open the main .bas file for your game first.'
    }
    $sourcePath = (Get-Item -LiteralPath $Source).FullName
    $generator = $null
    if ($Assets) {
        if (-not (Test-Path -LiteralPath $Assets -PathType Container)) { throw 'The selected assets folder does not exist.' }
        $Assets = (Get-Item -LiteralPath $Assets).FullName
    } elseif ($sourcePath -ieq (Join-Path $script:ConsoleRoot 'tools/console/demos/wav-raiders/wav-raiders.bas')) {
        $generator = Join-Path $script:ConsoleRoot 'tools/console/demos/wav-raiders/make-assets.py'
    } elseif ($sourcePath -ieq (Join-Path $script:ConsoleRoot 'tools/console/demos/langtons-ants/ants-console.bas')) {
        $Assets = Join-Path $script:ConsoleRoot 'tools/console/demos/langtons-ants/assets'
    } else {
        $nearby = Join-Path (Split-Path -Parent $sourcePath) 'assets'
        if (Test-Path -LiteralPath $nearby -PathType Container) { $Assets = $nearby }
    }
    # Separate same-named games in different directories and never replace source folders.
    $sha = [Security.Cryptography.SHA256]::Create()
    try { $hash = [BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($sourcePath.ToLowerInvariant()))).Replace('-', '').Substring(0, 12).ToLowerInvariant() }
    finally { $sha.Dispose() }
    $sourceName = [IO.Path]::GetFileNameWithoutExtension($sourcePath)
    if ($Target -eq 'go') {
        if (-not $Name) { $Name = Get-DefaultGoGameName $sourceName }
        $nameError = Get-GoGameNameError $Name
        if ($nameError) { throw $nameError }
    } elseif (-not $Name) { $Name = $sourceName }
    $slug = ($sourceName -replace '[^A-Za-z0-9_-]', '-').Trim('-')
    if (-not $slug) { $slug = 'game' }
    $output = Join-Path $script:ConsoleRoot ".build/desktop/packages/$slug-$hash/$Target"
    $packageName = if ($Target -eq 'go') { 'game-station-go.zip' } else { 'game.apk' }
    $destination = $null
    if ($Delivery -eq 'device') {
        if ($Target -ne 'chromecast') { throw 'Direct Android installation is currently available for Chromecast only.' }
        Assert-SfdAndroidDevice $Device
    } elseif ($Device) { throw 'Use --delivery device with --device.' }
    if ($Target -ne 'go' -and $Delivery -in @('sd','bundle')) { throw 'SD-card installs and game installer bundles are only available for GSG.' }
    if ($Target -eq 'go' -and ($Delivery -ne 'package' -or $Artwork.Count)) {
        . (Join-Path $PSScriptRoot 'gsg-tools.ps1')
        foreach ($spec in $script:GsgArtSpecs) { if ($Artwork.($spec.Key)) { $null=Test-GsgImage $Artwork.($spec.Key) $spec.Key } }
    }
    if ($Delivery -eq 'sd') {
        $cardInfo=Get-GsgCard $SdCard; $destination=$cardInfo.Root
        if ($cardInfo.Theme -ne 'GSG' -and ($Artwork.System -or $Artwork.Logo -or $Artwork.Background)) { throw "System artwork needs the GSG theme. The card currently selects '$($cardInfo.Theme)'. Select GSG on the handheld, or clear the system image slots." }
    }
    if ($RequireOutput -and -not $OutputFile -and $Delivery -notin @('sd','device')) { throw 'Choose an output directory and filename with Save as (headless: --output FILE).' }
    if ($OutputFile -and $Delivery -ne 'sd') {
        $destination = [IO.Path]::GetFullPath($OutputFile)
        $extension = if ($Target -eq 'go') { '.zip' } else { '.apk' }
        if ([IO.Path]::GetExtension($destination) -ine $extension) { throw "Output filename must end in $extension for this target." }
        if (-not (Test-Path -LiteralPath (Split-Path -Parent $destination) -PathType Container)) { throw 'Choose an existing output directory.' }
        if (Test-Path -LiteralPath $destination -PathType Container) { throw 'Choose an output filename, not a directory.' }
        if ($Assets -and $destination.StartsWith($Assets.TrimEnd('\', '/') + '\', [StringComparison]::OrdinalIgnoreCase)) { throw 'Save the package outside the input assets folder.' }
        if ((Test-Path -LiteralPath $destination) -and -not $Overwrite) { throw 'That output file already exists. Choose another filename or confirm replacement (headless: --overwrite).' }
    }
    if ($Delivery -eq 'device' -and -not $OutputFile) { $destination = Join-Path $output $packageName }
    [pscustomobject]@{
        Source = $sourcePath; Target = $Target; Assets = $Assets; Generator = $generator
        Output = $output; Package = (Join-Path $output $packageName); Name = $Name; Destination = $destination
        BuildKey = "$Target-$hash"; Delivery=$Delivery; SdCard=$SdCard; Artwork=$Artwork; Device=$Device
        Controls = (Get-SfdControllerMapping $Controls)
    }
}

function Export-ConsolePackage {
    param([string]$Package, [string]$Destination, [switch]$Overwrite)
    $staged = Join-Path (Split-Path -Parent $Destination) ('.qb64-export-' + [Guid]::NewGuid().ToString('N') + '.tmp')
    try {
        [IO.File]::Copy($Package, $staged)
        if ($Overwrite -and [IO.File]::Exists($Destination)) { [IO.File]::Replace($staged, $Destination, [NullString]::Value) }
        else { [IO.File]::Move($staged, $Destination) }
    } finally { if ([IO.File]::Exists($staged)) { [IO.File]::Delete($staged) } }
}

function Get-ConsoleProgress {
    param([string]$Line, $Current)
    $stage = $null; $percent = $null; $detail = ''
    switch -Regex ($Line) {
        '^Checking the build environment' { $stage = 'Checking build environment'; break }
        '^Preparing Linux build tools' { $stage = 'Installing Linux dependencies'; break }
        '^Preparing demo artwork' { $stage = 'Preparing demo assets'; break }
        '^Compiling your game' { $stage = 'Preparing compiler and tools'; break }
        '^Downloading (.+)\.\.\.' { $stage = 'Downloading tools'; $detail = $Matches[1]; $percent = 0; break }
        '^Testing tool mirrors' { $stage = 'Finding fast download mirrors'; break }
        '^QB64_DOWNLOAD: (\d+) (\d+) (\d+)' { $stage = 'Downloading tools'; $percent = [int]$Matches[1]; $detail = ('{0:N1} of {1:N1} MB received' -f ([double]$Matches[2] / 1MB), ([double]$Matches[3] / 1MB)); break }
        '^QB64_PROGRESS: (\d+)% \| ([^|]+) \| (.*)$' { $percent = [Math]::Min(100, [int]$Matches[1]); $stage = $Matches[2]; $detail = $Matches[3]; break }
        '^Preparing bundled (.+)\.\.\.' { $stage = 'Unpacking bundled tools'; $detail = $Matches[1]; break }
        '^Building the Linux QB64 compiler' { $stage = 'Building the QB64 compiler (first build)'; break }
        '^Building .+ for (gamestation-go|iircade|chromecast)' { $stage = 'Translating BASIC'; break }
        '^QB64_STAGE: (.+)' { $stage = $Matches[1]; break }
        '^-- (The C compiler|Configuring|Detecting)' { $stage = 'Configuring native build'; break }
        '^\[(\d+)/(\d+)\]\s*(.*)' {
            $done = [int]$Matches[1]; $total = [int]$Matches[2]
            if ($total -gt 0) { $stage = 'Compiling game'; $percent = [int][Math]::Floor(100 * $done / $total); $detail = "$done of $total build steps" }; break
        }
        '^Saving package to ' { $stage = 'Saving your package'; break }
        '^Ready: ' { $stage = 'Ready'; $percent = 100; break }
        '^Build tools are ready' { $stage = 'Tools ready'; $percent = 100; break }
        '^ERROR: ' { $stage = 'Build failed'; $detail = $Line.Substring(7); break }
    }
    if (-not $stage -and $Current -and $Current.Stage -eq 'Downloading tools') {
        $fields = @($Line.Trim() -split '\s+')
        if ($fields.Count -ge 12 -and $fields[0] -match '^\d{1,3}$' -and $fields[2] -match '^\d{1,3}$') {
            $stage = $Current.Stage; $percent = [Math]::Min(100, [int]$fields[2])
            $detail = "$($fields[3]) of $($fields[1]) received; estimated time left $($fields[10])"
        }
    }
    if ($stage) { [pscustomobject]@{ Stage = $stage; Percent = $percent; Detail = $detail } }
}
