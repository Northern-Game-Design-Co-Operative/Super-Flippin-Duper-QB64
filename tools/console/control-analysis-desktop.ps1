# UI thread only polls a separate, hidden worker. No BASIC or C# runs on the UI thread.
$script:analysisBusy=$false
$script:controlAnalysis=$null
$script:analysisProcess=$null
$script:analysisFailure=''
$analysisTimer=New-Object Windows.Forms.Timer
$analysisTimer.Interval=150

function Update-ControlSummary {
    if($script:controllerError) { $controlsSummary.Text='Controls need review'; return }
    if($script:controlAnalysis) {
        $missing=@(Get-SfdControlCoverage $script:controlAnalysis $script:controllerMapping (Get-SelectedTarget)).Count
        $warnings=@($script:controlAnalysis.Warnings).Count
        $pointerReview=($script:controlAnalysis.MouseX -or $script:controlAnalysis.MouseY) -and ((Get-SelectedTarget) -ne 'go' -or $script:controllerMapping.TrackballMode -ne 'mouse')
        $origin=if($script:controlsSaved) { 'Saved controls kept' } else { 'Suggested controls ready' }
        $controlsSummary.Text=if($missing -or $warnings -or $pointerReview) { "$origin - review Analysis ($missing unassigned, $($warnings + [int]$pointerReview) notes)." } else { "$origin - review or compile." }
    } else { $controlsSummary.Text=Get-SfdControllerSummary $script:controllerMapping }
}

function Stop-ControlAnalysis {
    $analysisTimer.Stop()
    if($script:analysisProcess) {
        if(-not $script:analysisProcess.HasExited) { $script:analysisProcess.Kill(); $null=$script:analysisProcess.WaitForExit(2000) }
        $script:analysisProcess.Dispose(); $script:analysisProcess=$null
    }
    $script:analysisBusy=$false
}

function Finish-ControlAnalysis([string]$Failure) {
    Stop-ControlAnalysis
    $script:analysisFailure=$Failure
    Restore-ControllerMapping
    if($Failure -and -not $script:controlsSaved) { $script:controllerError='Analysis did not finish. Open Configure controls and save a manual mapping, or retry analysis.' }
    Set-BuildBusy $false
    $progressBar.Style='Continuous'; $progressBar.Value=0
    Refresh-Selection
    Update-ControlSummary
    if($Failure) {
        $status.Text='Control analysis failed. Retry analysis or review controls manually.'
        $details.Text="WARNING [AUDIT-INCOMPLETE]: $Failure`r`nSaved mappings, if present, were preserved. Open Configure controls to review or save a manual mapping."
    } else {
        $details.Text=Get-SfdAnalysisText $script:controlAnalysis $script:controllerMapping (Get-SelectedTarget)
        $compatibilityBanner.Text=Get-SfdCompatibilityText $script:controlAnalysis
        $compatibilityBanner.Visible=(@($script:controlAnalysis.Compatibility).Count -gt 0 -or @($script:controlAnalysis.AuditNotes).Count -gt 0)
        $compatibilityBanner.ForeColor=[Drawing.Color]::FromArgb(255,85,85)
        $auditLog=Join-Path $script:analysisFolder 'analysis.log'
        [IO.File]::WriteAllText($auditLog,$details.Text,[Text.UTF8Encoding]::new($false))
        if(@($script:controlAnalysis.Compatibility).Count -or @($script:controlAnalysis.AuditNotes).Count) {
            $status.Text='Compatibility warnings found. Review the red warning area.'
        }
    }
}

function Update-ControlAnalysis {
    if(-not $script:analysisProcess) { return }
    try {
        $elapsed=[DateTime]::UtcNow-$script:analysisStarted
        if(-not $script:analysisProcess.HasExited) {
            if($elapsed.TotalSeconds -gt 45) { throw 'Analysis exceeded 45 seconds and was stopped. The source may be unusually large or complex.' }
            $status.Text=('Analyzing BASIC controls, compatibility and included files... {0:N0}s. Please wait; setup is temporarily locked.' -f $elapsed.TotalSeconds)
            return
        }
        $result=Get-Content -LiteralPath (Join-Path $script:analysisFolder 'result.json') -Raw | ConvertFrom-Json
        if($script:analysisProcess.ExitCode -ne 0 -or -not $result.Success) { throw ([string]$result.Error) }
        if($result.Analysis.Source -ne [IO.Path]::GetFullPath($sourceBox.Text) -or $result.Analysis.Target -ne (Get-SelectedTarget)) { throw 'The analysis result belongs to a different source or target. Reopen the file to retry.' }
        $script:controlAnalysis=$result.Analysis
        Finish-ControlAnalysis ''
    } catch { Finish-ControlAnalysis $_.Exception.Message }
}
$analysisTimer.Add_Tick({ Update-ControlAnalysis })

function Start-ControlAnalysis {
    if($script:buildProcess) { return }
    Stop-ControlAnalysis
    $script:controlAnalysis=$null; $script:analysisFailure=''
    $compatibilityBanner.Visible=$false
    if(-not $sourceBox.Text -or -not (Test-Path -LiteralPath $sourceBox.Text -PathType Leaf)) { Restore-ControllerMapping; Refresh-Selection; return }
    $script:analysisBusy=$true
    Set-BuildBusy $true
    $openOutput.Enabled=$false; $testHelp.Enabled=$false
    $controlsSummary.Text='Analyzing controls...'
    $progressBar.Style='Marquee'
    $status.Text='Analyzing BASIC controls, compatibility and included files... Please wait; setup is temporarily locked.'
    $details.Text='Checking compatibility and input, and preparing controller suggestions. This runs locally and does not execute your BASIC program.'
    $script:analysisStarted=[DateTime]::UtcNow
    try {
        $script:analysisFolder=Join-Path $script:ConsoleRoot ('.build/desktop/analysis/'+[Guid]::NewGuid().ToString('N'))
        $null=[IO.Directory]::CreateDirectory($script:analysisFolder)
        $request=Join-Path $script:analysisFolder 'request.json'
        [IO.File]::WriteAllText($request,(@{Source=$sourceBox.Text;Target=(Get-SelectedTarget)} | ConvertTo-Json),[Text.UTF8Encoding]::new($false))
        $worker=Join-Path $PSScriptRoot 'control-analysis-worker.ps1'
        $command="& '"+$worker.Replace("'","''")+"' -RequestFile '"+$request.Replace("'","''")+"'"
        $start=New-Object Diagnostics.ProcessStartInfo
        $start.FileName=Join-Path $env:SystemRoot 'System32/WindowsPowerShell/v1.0/powershell.exe'
        $start.Arguments='-NoProfile -NonInteractive -ExecutionPolicy Bypass -EncodedCommand '+[Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($command))
        $start.UseShellExecute=$false; $start.CreateNoWindow=$true; $start.WindowStyle='Hidden'
        $script:analysisProcess=[Diagnostics.Process]::Start($start)
        $analysisTimer.Start()
    } catch { Finish-ControlAnalysis $_.Exception.Message }
}

function Wait-ControlAnalysisForTest {
    while($script:analysisBusy) { Start-Sleep -Milliseconds 30; Update-ControlAnalysis }
    if($script:analysisFailure) { throw $script:analysisFailure }
}
