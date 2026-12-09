param([string]$OutputRoot)
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot '../desktop-common.ps1')
if(-not $OutputRoot) {$OutputRoot=Join-Path $script:ConsoleRoot '.build/dependency-tests'}
$null=New-Item -ItemType Directory -Path $OutputRoot -Force
Initialize-SfdDependencies
$fixtures=Get-Content -LiteralPath (Join-Path $PSScriptRoot 'dependency-fixtures.json') -Raw | ConvertFrom-Json
$reports=@{}
foreach($fixture in $fixtures) {
    $folder=Join-Path $OutputRoot $fixture.name;$null=New-Item -ItemType Directory -Path $folder -Force
    $source=Join-Path $folder 'game.bas';[IO.File]::WriteAllText($source,$fixture.source,[Text.UTF8Encoding]::new($false))
    foreach($property in $fixture.files.PSObject.Properties) {[IO.File]::WriteAllText((Join-Path $folder $property.Name),$property.Value,[Text.UTF8Encoding]::new($false))}
    foreach($target in @('go','iircade','chromecast')) {
        $reports[$fixture.name+'-'+$target]=[SfdDependencies.Scanner]::Analyze($source,$target,[Collections.Generic.Dictionary[string,string]]::new())
    }
}
[IO.File]::WriteAllText((Join-Path $OutputRoot 'windows-reports.json'),($reports | ConvertTo-Json -Depth 12),[Text.UTF8Encoding]::new($false))
$folder=Join-Path $OutputRoot 'diagnostics';$null=New-Item -ItemType Directory -Path $folder -Force
$source=Join-Path $folder 'game.bas'
$code=@'
a& = _SNDOPEN("music.wav")
b& = _LOADIMAGE("missing.png")
OPEN "score.dat" FOR OUTPUT AS #1
CLOSE #1
OPEN "score.dat" FOR INPUT AS #1
'@
[IO.File]::WriteAllText($source,$code)
[IO.File]::WriteAllText((Join-Path $folder 'music.wav'),'sound fixture')
$report=Get-SfdDependencyDiagnostics (Get-ConsoleBuildPlan -Source $source -Target go)
if ($report.findings.Count -ne 4 -or $report.findings[0].warning -or -not $report.findings[1].warning -or $report.findings[3].status -ne 'May be created by the game') {throw 'Found, missing, or game-created files were reported incorrectly.'}
if ([IO.File]::ReadAllText($source) -ne $code) {throw 'Diagnostic altered its source.'}
[IO.File]::WriteAllText((Join-Path $OutputRoot 'windows-diagnostics.json'),($report | ConvertTo-Json -Depth 8),[Text.UTF8Encoding]::new($false))
'Windows dependency scanner and advisory diagnostics checks passed.'
