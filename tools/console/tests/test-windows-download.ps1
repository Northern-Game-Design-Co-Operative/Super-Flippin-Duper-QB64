$ErrorActionPreference = 'Stop'
Add-Type -Path (Join-Path $PSScriptRoot '../segmented-download.cs')
Add-Type -Path (Join-Path $PSScriptRoot 'download-fixture.cs')
$fixture = [DownloadFixture]::new()
$directory = Join-Path $PSScriptRoot ('../../../.build/download-tests/' + [Guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Path $directory -Force
$hash = [Security.Cryptography.SHA256]::Create()
try {
    $expected = [BitConverter]::ToString($hash.ComputeHash($fixture.Data)).Replace('-', '').ToLowerInvariant()
    $destination = Join-Path $directory 'archive'
    [Qb64Download]::Download(@($fixture.Url + '/range'), $expected, $destination)
    if (-not [Qb64Download]::Verified($destination, $expected) -or $fixture.RangeRequests -lt 4) { throw 'Segmented transfer did not complete correctly.' }
    $count = $fixture.RangeRequests
    [Qb64Download]::Download(@($fixture.Url + '/range'), $expected, $destination)
    if ($fixture.RangeRequests -ne $count) { throw 'Verified cache was not reused.' }
    foreach ($route in @('/full', '/bad-range')) {
        $output = Join-Path $directory ($route.Substring(1))
        [Qb64Download]::Download(@($fixture.Url + $route), $expected, $output)
        if (-not [Qb64Download]::Verified($output, $expected)) { throw 'Full fallback failed.' }
    }
    $previous = Join-Path $directory 'previous'
    [IO.File]::WriteAllText($previous, 'keep this')
    foreach ($route in @('/corrupt', '/truncated')) {
        $rejected = $false
        try { [Qb64Download]::Download(@($fixture.Url + $route), $expected, $previous) } catch { $rejected = $true }
        if (-not $rejected -or [IO.File]::ReadAllText($previous) -ne 'keep this') { throw 'Invalid data replaced an existing file.' }
    }
    $mixed = Join-Path $directory 'mixed'
    [Qb64Download]::Download(@($fixture.Url + '/truncated', $fixture.Url + '/range'), $expected, $mixed)
    if (-not [Qb64Download]::Verified($mixed, $expected)) { throw 'Alternate source retry failed.' }
    Write-Output 'Windows download checks passed: ranges, cache, non-range fallback, malformed ranges, corruption, truncation and alternate-source retry.'
} finally { $fixture.Dispose(); $hash.Dispose() }
