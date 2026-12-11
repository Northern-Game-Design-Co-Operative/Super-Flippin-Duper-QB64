param(
    [string]$Source, [string]$Target = 'go', [string]$Demo, [string]$Assets,
    [string]$Distro = $env:QB64_WSL_DISTRO,
    [ValidatePattern('^(auto|[1-9][0-9]*)$')][string]$Jobs = 'auto', [switch]$NoBuildCache,
    [switch]$Check, [switch]$NoSetup, [switch]$Help, [string]$OutputFile, [switch]$Overwrite, [switch]$PrepareTools, [switch]$ShareCompiler,
    [string]$Name, [ValidateSet('package','sd','bundle','device')][string]$Delivery='package', [string]$SdCard, [string]$ArtworkFile, [string]$ControlsFile, [string]$Device,
    [string]$DependenciesFile, [switch]$AnalyzeDependencies
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'desktop-common.ps1')
if ($Help) {
    @'
Super Flippin Duper QB64 - headless compiler

  "Open Super Flippin Duper QB64.cmd" -Headless -Demo wav-raiders -Target go -OutputFile "WAV Raiders.zip"
  "Open Super Flippin Duper QB64.cmd" -Headless -Source "C:\My Game\game.bas" -Target iircade -OutputFile "game.apk"
  "Open Super Flippin Duper QB64.cmd" -Headless -Demo wav-raiders -Target chromecast -OutputFile "TV Game.apk"
  "Open Super Flippin Duper QB64.cmd" -Headless -ShareCompiler -OutputFile "Compiler.zip"

In PowerShell, put & before the quoted launcher filename.
Put -Headless first when using the .cmd launcher.

Options:
  -PrepareTools Prepare the selected target's tools without compiling a game
  -OutputFile Required destination filename (.zip for GSG, .apk for Android targets)
  -ShareCompiler Create the complete Windows compiler sharing ZIP (no game source)
  -Overwrite  Permit replacing an existing output file after a successful build
  -Delivery   package (default), sd (direct install), or bundle (game installer ZIP)
              device installs and launches on Chromecast; output APK is optional
  -Device     Paired ADB serial or Wireless debugging IP:port for -Delivery device
  -SdCard     Prepared community SD-card root for -Delivery sd; no -OutputFile needed
  -ArtworkFile JSON object mapping Cover, Screenshot, Marquee, System, Logo,
               Background to image paths (relative paths are beside the JSON file)
  -Demo       wav-raiders, mp3-visualizer, langtons-ants, smoke, snake, nishikihebi,
              box-zombies, galactic-defender, lineup-minesweeper, desert-rally
  -ControlsFile JSON object mapping controller buttons to keyboard keys;
                overrides automatic analysis and saved controller settings
  -Target     go (default), iircade or chromecast (Chromecast with Google TV)
  -Name       GSG executable name or Android launcher display name
  -Assets     Override the automatically detected/generated asset folder
  -AnalyzeDependencies Export file diagnostics without WSL or compilation
  -DependenciesFile Output JSON for -AnalyzeDependencies
  -Distro     Existing WSL distribution; blank automatically installs Debian 12
  -Check      Check inputs and installed tools without compiling or downloading
  -Jobs       auto (default) or positive compilation worker count
  -NoBuildCache Bypass compiled artifact reuse
  -NoSetup    Fail if Linux prerequisites are missing, instead of installing them

Progress and errors go to the terminal and a game-named log. Exit code 0 means
success, 3010 means restart Windows and rerun, other nonzero codes mean failure.
First setup may show a Windows administrator prompt. --check/--no-setup never install WSL.
Builds use the same demo assets and output locations as the Windows app.
'@
    exit 0
}
try {
    if($AnalyzeDependencies -and ($PrepareTools -or $ShareCompiler -or $Check -or $Delivery -ne 'package')) {throw 'Dependency diagnosis accepts source, target, assets and a report path, without build or delivery actions.'}
    $controls = Get-SfdControllerMapping
    if ($ControlsFile) { $controls = Get-SfdControllerMapping (Get-Content -LiteralPath $ControlsFile -Raw | ConvertFrom-Json) }
    $artwork=@{}
    if ($ArtworkFile) {
        $artworkPath=[IO.Path]::GetFullPath($ArtworkFile)
        $selected=Get-Content -LiteralPath $artworkPath -Raw | ConvertFrom-Json
        foreach ($property in $selected.PSObject.Properties) {
            if ($property.Name -notin @('Cover','Screenshot','Marquee','System','Logo','Background')) { throw "Unknown artwork slot: $($property.Name)" }
            $path=[string]$property.Value
            if (-not [IO.Path]::IsPathRooted($path)) { $path=Join-Path (Split-Path -Parent $artworkPath) $path }
            $artwork[$property.Name]=$path
        }
    }
    if ($Target -ne 'go' -and $ArtworkFile) { throw 'Menu artwork is only available for GSG.' }
    if ($SdCard -and $Delivery -ne 'sd') { throw 'Use -Delivery sd with -SdCard.' }
    if ($Delivery -eq 'sd' -and $OutputFile) { throw 'Direct SD installs use -SdCard instead of -OutputFile.' }
    if ($PrepareTools -and ($Source -or $Demo -or $Name -or $OutputFile -or $Check -or $Delivery -ne 'package' -or $SdCard -or $ArtworkFile -or $ControlsFile -or $Device -or $Assets)) { throw 'Tool preparation accepts a target and optional distro/NoSetup, without build options.' }
    if ($Demo -and $Source) { throw 'Choose either -Demo or -Source, not both.' }
    if ($Demo) {
        $relative = switch ($Demo) {
            'wav-raiders' { 'tools/console/demos/wav-raiders/wav-raiders.bas' }
            'mp3-visualizer' { 'tools/console/demos/mp3-visualizer/mp3-visualizer.bas' }
            'langtons-ants' { 'tools/console/demos/langtons-ants/ants-console.bas' }
            'smoke' { 'tools/console/smoke.bas' }
            'snake' { 'tools/console/demos/snake/snake.bas' }
            'nishikihebi' { 'tools/console/demos/nishikihebi/nishikihebi.bas' }
            'box-zombies' { 'tools/console/demos/box-zombies/box-zombies.bas' }
            'galactic-defender' { 'tools/console/demos/galactic-defender/galactic-defender.bas' }
            'lineup-minesweeper' { 'tools/console/demos/lineup-minesweeper/lineup-minesweeper.bas' }
            'desert-rally' { 'tools/console/demos/desert-rally/desert-rally.bas' }
            default { throw 'Unknown demo. Choose wav-raiders, mp3-visualizer, langtons-ants, smoke, snake, nishikihebi, box-zombies, galactic-defender, lineup-minesweeper, or desert-rally.' }
        }
        $Source = Join-Path $script:ConsoleRoot $relative
    }
    if($AnalyzeDependencies) {
        $plan=Get-ConsoleBuildPlan -Source $Source -Target $Target -Assets $Assets
        $report=Get-SfdDependencyDiagnostics $plan
        $reportPath=if($DependenciesFile) {[IO.Path]::GetFullPath($DependenciesFile)} else {Join-Path $script:ConsoleRoot ".build/desktop/diagnostics/$($plan.BuildKey).json"}
        if ([IO.Path]::GetExtension($reportPath) -ne '.json') { throw 'Choose a .json filename for the dependency report.' }
        $null=[IO.Directory]::CreateDirectory((Split-Path -Parent $reportPath))
        [IO.File]::WriteAllText($reportPath,($report | ConvertTo-Json -Depth 8),[Text.UTF8Encoding]::new($false))
        Write-Output "Dependency diagnostics exported: $reportPath"
        foreach ($finding in $report.findings) {
            if ($finding.warning) { Write-Output "WARNING $($finding.file):$($finding.line) $($finding.expression) - $($finding.warning)" }
        }
        foreach ($warning in $report.scan_warnings) { Write-Output "WARNING $warning" }
        exit 0
    }
    if ($ShareCompiler) {
        if ($Source -or $Demo -or $Device -or $Assets -or $Name -or $ControlsFile -or $ArtworkFile -or $SdCard -or
            $PrepareTools -or $Check -or $NoSetup -or $Delivery -ne 'package' -or $Target -ne 'go') {
            throw 'Share compiler accepts only an output ZIP and optional Overwrite, without game/build options.'
        }
        if (-not $OutputFile -or [IO.Path]::GetExtension($OutputFile) -ine '.zip') { throw 'Choose an output ZIP for Share compiler (--output FILE.zip).' }
        if ((Test-Path -LiteralPath $OutputFile) -and -not $Overwrite) { throw 'The output already exists. Use --overwrite to replace it.' }
        $plan = [pscustomobject]@{ Target = 'go'; Source = ''; Assets = ''; Destination = [IO.Path]::GetFullPath($OutputFile) }
    } elseif ($PrepareTools) {
        if ($Target -notin @('go', 'iircade', 'chromecast')) { throw 'Choose go, iircade or chromecast as the tools target.' }
        $plan = [pscustomobject]@{ Target = $Target; Source = ''; Assets = ''; Destination = '' }
    } else {
        $plan = Get-ConsoleBuildPlan -Source $Source -Target $Target -Assets $Assets -Name $Name -OutputFile $OutputFile -RequireOutput -Overwrite:$Overwrite -Delivery $Delivery -SdCard $SdCard -Artwork $artwork -Controls $controls -Device $Device
        if(-not $ControlsFile) {
            Write-Output 'Analyzing BASIC controls and included files...'
            try { $analysis=Invoke-SfdControlAnalysis $plan.Source $Target }
            catch { throw ('Control analysis failed: '+$_.Exception.Message+' Supply -ControlsFile with a reviewed mapping to build manually.') }
            $savedControls=Get-SfdControllerSettingsPath $plan.Source $Target
            if(Test-Path -LiteralPath $savedControls) {
                $controls=Get-SfdControllerMapping (Get-Content -LiteralPath $savedControls -Raw | ConvertFrom-Json)
                Write-Output 'Saved controller mapping preserved.'
            } else { $controls=Get-SfdControllerMapping $analysis.Mapping }
            $plan.Controls=$controls
            Write-Output (Get-SfdAnalysisText $analysis $controls $Target)
        }
    }
    $runFolder = Join-Path $script:ConsoleRoot ('.build/desktop/runs/' + [DateTime]::Now.ToString('yyyyMMdd-HHmmss') + '-' + [Guid]::NewGuid().ToString('N').Substring(0, 8))
    $null = New-Item -ItemType Directory -Path $runFolder -Force
    if($analysis) { [IO.File]::WriteAllText((Join-Path $runFolder 'control-analysis.json'),($analysis | ConvertTo-Json -Depth 12),[Text.UTF8Encoding]::new($false)) }
    $requestFile = Join-Path $runFolder 'request.json'
    $explicitAssets = if ($Assets) { $plan.Assets } else { '' }
    @{ Source = $plan.Source; Target = $plan.Target; Name = $Name; Assets = $explicitAssets; Distro = $Distro; Jobs=$Jobs; NoBuildCache=[bool]$NoBuildCache; Check = [bool]$Check; NoSetup = [bool]$NoSetup; OutputFile = $(if ($Delivery -eq 'device' -and -not $OutputFile) { '' } else { $plan.Destination }); Device = $Device; Overwrite = [bool]$Overwrite; PrepareTools = [bool]$PrepareTools; Delivery=$Delivery; SdCard=$SdCard; Artwork=$artwork; Controls=$controls; Action=$(if ($ShareCompiler) { 'ShareCompiler' } else { 'Build' }) } |
        ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $requestFile -Encoding UTF8
    if (-not $PrepareTools) { Write-Output "Source: $($plan.Source)" }
    Write-Output "Target: $($plan.Target)"
    if (-not $PrepareTools) { Write-Output "Output: $($plan.Destination)" }
    Write-Output "Build log: $(Get-ConsoleBuildLogPath -RunFolder $runFolder -Source $plan.Source -Target $plan.Target -PrepareTools:$PrepareTools)"
    & "$env:SystemRoot/System32/WindowsPowerShell/v1.0/powershell.exe" -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'desktop-worker.ps1') -Request $requestFile -Console
    $code = $LASTEXITCODE
    if ($code -eq 0) {
        $result = Get-Content -LiteralPath (Join-Path $runFolder 'result.json') -Raw | ConvertFrom-Json
        if (-not $result.Success) { throw 'The builder did not report success. See the build log.' }
    }
    exit $code
} catch {
    [Console]::Error.WriteLine('ERROR: ' + $_.Exception.Message)
    exit 1
}
