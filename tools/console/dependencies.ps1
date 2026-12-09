function Initialize-SfdDependencies {
    if (-not ('SfdDependencies.Scanner' -as [type])) {
        Add-Type -Path (Join-Path $PSScriptRoot 'dependency-analysis.cs')
    }
}

function Get-SfdDependencyDiagnostics($Plan) {
    Initialize-SfdDependencies
    $report = [SfdDependencies.Scanner]::Analyze($Plan.Source, $Plan.Target, [Collections.Generic.Dictionary[string,string]]::new())
    $project = Split-Path -Parent $Plan.Source
    $roots = @($Plan.Assets, $project, (Join-Path $project 'assets')) | Where-Object { $_ } | Select-Object -Unique
    $generated = @('sprites.bmp', 'music.wav', 'laser.wav', 'burst.wav', 'shield.wav')
    $written = @{}
    foreach ($row in $report.rows) {
        if ($row.kind -eq 'write' -and $row.expected) { $written[$row.expected] = $true }
    }

    $scanWarnings = @($report.errors)
    $findings = foreach ($row in $report.rows) {
        $path = ''
        $warning = ''
        $status = 'Found'
        $name = ([string]$row.expected).Replace('\', '/')
        if ($row.kind -eq 'include') {
            $path = $row.include_source
            if (-not $path -or -not (Test-Path -LiteralPath $path -PathType Leaf)) { $warning = 'Missing BASIC include' }
        } elseif ($row.kind -eq 'directory') {
            $warning = 'CHDIR can change where the game looks for files'
        } elseif ($row.nonportable -or $name -match '(^/|[:*?"<>|]|(^|/)\.\.(/|$))') {
            $warning = 'Use a game-relative path on the console'
        } elseif ($row.kind -eq 'write') {
            $status = 'Game output'
        } elseif ($row.kind -eq 'probe') {
            $status = 'Existence check'
        } elseif (-not $name) {
            $warning = 'Filename is determined at runtime. Check the game files folder.'
        } elseif ($Plan.Generator -and $name -cin $generated) {
            $status = 'Generated at build time'
        } else {
            $candidates = @($roots | ForEach-Object { Join-Path $_ $name })
            $parts = $name.Split('/')
            if ($Plan.Assets -and $parts.Count -gt 1 -and $parts[0] -ieq (Split-Path -Leaf $Plan.Assets)) {
                $candidates += Join-Path $Plan.Assets ($parts[1..($parts.Count - 1)] -join '/')
            }
            $path = $candidates | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1
            if (-not $path) {
                if ($written.ContainsKey($row.expected)) { $status = 'May be created by the game' }
                else { $warning = 'File not found in the project or game files folder' }
            } elseif ($Plan.Target -ne 'go' -or $row.kind -ne 'sound' -or $row.expression -notmatch '^"[^\"]*"$') {
                if (-not $Plan.Assets -or -not $path.StartsWith($Plan.Assets.TrimEnd('\', '/') + '\', [StringComparison]::OrdinalIgnoreCase)) {
                    $warning = 'File is outside the selected game files folder and may be absent from the package'
                }
            }
        }
        if ($warning) { $status = 'Check file' }
        [pscustomobject]@{ file=$row.file; line=$row.line; kind=$row.kind; expression=$row.expression; expected=$row.expected; path=$path; possible=$row.possible; status=$status; warning=$warning }
    }
    [pscustomobject]@{ source=$report.source; target=$report.target; findings=@($findings); scan_warnings=$scanWarnings }
}
