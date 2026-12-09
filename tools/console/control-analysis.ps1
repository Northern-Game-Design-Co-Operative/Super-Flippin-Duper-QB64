# Shared analysis/report functions. Loading this file does not compile C# or run analysis.
function Invoke-SfdControlAnalysis([string]$Source, [string]$Target = 'go') {
    if (-not ('SfdControls.Analyzer' -as [type])) {
        Add-Type -Path (Join-Path $PSScriptRoot 'control-analysis.cs')
    }
    $report = [SfdControls.Analyzer]::Analyze($Source, $Target)
    $mapping = Get-SfdControllerMapping
    foreach ($inputSpec in $script:ControllerSchema.inputs) { $mapping[$inputSpec.id] = 'none' }
    $mapping.Home='exit'; $mapping.TrackballMode='disabled'; $mapping.SpinnerMode='disabled'
    $available = @($script:ControllerSchema.inputs | Where-Object { $Target -eq 'go' -or -not $_.goOnly } | ForEach-Object id)
    $keys = @($report.Findings | ForEach-Object Key | Select-Object -Unique)
    $supported = @($script:ControllerSchema.keys.id)
    $groups = @($report.Findings | Group-Object Group)
    # Selection policy is fixed and repeatable; action labels are never invented.
    foreach ($direction in @('Left','Right','Up','Down')) {
        $key=$direction.ToLowerInvariant()
        if ($key -cin $keys) { $mapping[$direction]=$key }
    }
    foreach ($cluster in @(@('a','d','w','s'), @('upper_a','upper_d','upper_w','upper_s'))) {
        if (($cluster[0] -cin $keys -and $cluster[1] -cin $keys) -or ($cluster[2] -cin $keys -and $cluster[3] -cin $keys)) {
            $directions=@('Left','Right','Up','Down')
            for($i=0;$i -lt 4;$i++) { if ($mapping[$directions[$i]] -eq 'none' -and $cluster[$i] -cin $keys) { $mapping[$directions[$i]]=$cluster[$i] } }
        }
    }
    if ('return' -cin $keys) { $mapping.Start='return' }
    if ('escape' -cin $keys) { $mapping.Back='escape' }
    if ($Target -eq 'go') {
        foreach ($digit in 0..9) { if ([string]$digit -cin $keys) { $mapping["Keypad$digit"]=[string]$digit } }
        if ('asterisk' -cin $keys) { $mapping.KeypadStar='asterisk' }
        if ('hash' -cin $keys) { $mapping.KeypadHash='hash' }
        if ($report.MouseX -or $report.MouseY) { $mapping.TrackballMode='mouse' }
    }
    $priority=@('space','lctrl','rctrl','z','x','upper_z','upper_x','mouse_left','mouse_right','mouse_middle','lshift','rshift','tab','p','upper_p')
    # Keep a true mouse click available for aiming games; keyboard alternatives
    # may also reposition the cursor, so they are not a substitute for clicking.
    if($report.MouseX -or $report.MouseY) { $priority=@('mouse_left','mouse_right','mouse_middle')+@($priority | Where-Object { $_ -notlike 'mouse_*' }) }
    $ordered=@($priority | Where-Object { $_ -cin $keys }) + @($keys | Where-Object { $_ -cnotin $priority } | Sort-Object -CaseSensitive)
    foreach ($key in $ordered) {
        if ($key -cnotin $supported) { continue }
        $assigned=@($available | ForEach-Object { $mapping[$_] })
        $needed=@($groups | Where-Object { $key -cin $_.Group.Key -and -not @($_.Group.Key | Where-Object { $_ -cin $assigned }).Count })
        if (-not $needed.Count) { continue }
        $button=@(@('A','B','X','Y','L1','R1','L2','R2','Start','Back','Settings','Credit') | Where-Object { $_ -in $available -and $mapping[$_] -eq 'none' } | Select-Object -First 1)
        if ($button.Count) { $mapping[$button[0]]=$key }
    }
    foreach($combo in $report.Combinations) {
        foreach($pair in @(@('Left','Right'),@('Up','Down'))) {
            if($mapping[$pair[0]] -cin $combo.Keys -and $mapping[$pair[1]] -cin $combo.Keys) {
                $key=$mapping[$pair[1]]
                $actionIds=@('A','B','X','Y','L1','R1','L2','R2','Start','Back','Settings','Credit') | Where-Object { $_ -in $available }
                if($key -cnotin @($actionIds | ForEach-Object { $mapping[$_] })) {
                    $free=@($actionIds | Where-Object { $mapping[$_] -eq 'none' } | Select-Object -First 1)
                    if($free.Count) { $mapping[$free[0]]=$key }
                }
            }
        }
    }
    if ($report.AnyKey) {
        if ($mapping.Start -eq 'none') { $mapping.Start='return' }
        if ($mapping.A -eq 'none') { $mapping.A='space' }
    }
    if (-not $report.Findings.Count -and -not $report.AnyKey -and -not $report.MouseX -and -not $report.MouseY) { $mapping=Get-SfdControllerMapping }
    [pscustomobject]@{ Version=3; Source=[IO.Path]::GetFullPath($Source); Target=$Target; Findings=@($report.Findings); Warnings=@($report.Warnings); Notes=@($report.Notes); Files=@($report.Files); Compatibility=@($report.Compatibility); AuditNotes=@($report.AuditNotes); Combinations=@($report.Combinations); MouseX=$report.MouseX; MouseY=$report.MouseY; AnyKey=$report.AnyKey; Mapping=$mapping }
}

function Get-SfdCompatibilityText($Analysis) {
    if (-not $Analysis) { return 'WARNING [AUDIT-INCOMPLETE]: Compatibility analysis is unavailable. Reopen the file or use Reanalyze.' }
    $lines=[Collections.Generic.List[string]]::new()
    $findings=@($Analysis.Compatibility)
    $lines.Add("Compatibility audit for $($Analysis.Target): $($findings.Count) potential issue(s). Warnings do not block compilation.")
    if($Analysis.Target -in @('iircade','chromecast')) { $lines.Add('Android builds support 32-bit and 64-bit variants; both target-size branches are inspected.') }
    foreach($finding in $findings) {
        $branch=if($finding.PossibleBranch) { ' [possible conditional branch]' } else { '' }
        $lines.Add("WARNING [$($finding.Code)] $($finding.File):$($finding.Line)$branch - $($finding.Message) Source: $($finding.Evidence)")
    }
    foreach($note in @($Analysis.AuditNotes)) { $lines.Add("WARNING [AUDIT-INCOMPLETE]: $note") }
    $lines.Add('Static checks cover known patterns only; successful compilation and device testing are still needed. _INTEGER64 arithmetic is supported on 32-bit targets.')
    $lines -join "`r`n"
}

function Get-SfdControlCoverage($Analysis, $Mapping, [string]$Target) {
    if (-not $Analysis) { return @() }
    $normalized=Get-SfdControllerMapping $Mapping
    $keys=@($script:ControllerSchema.inputs | Where-Object {
        ($Target -eq 'go' -or -not $_.goOnly) -and
        ($_.id -notlike 'Keypad*' -or $normalized.GoMode -eq 'keypad') -and
        ($_.id -notlike 'Trackball*' -or $normalized.TrackballMode -eq 'keys') -and
        ($_.id -notlike 'Spinner*' -or ($normalized.GoMode -eq 'spinner' -and $normalized.SpinnerMode -eq 'keys'))
    } | ForEach-Object { $normalized[$_.id] })
    @($Analysis.Findings | Group-Object Group | Where-Object { -not @($_.Group.Key | Where-Object { $_ -cin $keys }).Count })
}

function Get-SfdAnalysisText($Analysis, $Mapping, [string]$Target) {
    if (-not $Analysis) { return 'Control analysis is unavailable. Choose controls manually or reopen the BASIC file to retry.' }
    $missing=@(Get-SfdControlCoverage $Analysis $Mapping $Target)
    $lines=[Collections.Generic.List[string]]::new()
    $lines.Add((Get-SfdCompatibilityText $Analysis)); $lines.Add('')
    $lines.Add("Analyzed $(@($Analysis.Files).Count) source/include files. $(@($Analysis.Findings).Count) input occurrences. $($missing.Count) input checks need assignment.")
    $lines.Add('Mappings use fixed conventions: arrows/WASD for directions, Enter for Start, Escape for Back, then action buttons. Test the resulting layout in the game.')
    $lines.Add('Alternatives cover the same tested condition, not necessarily every side effect. A mapped key must cover every place it is used.')
    if ($Target -eq 'chromecast') { $lines.Add('Chromecast mappings describe a paired gamepad. The stock remote has fewer buttons and may not cover every game action.') }
    if ($Analysis.AnyKey) { $lines.Add('Any-key input detected; Start/Enter and A/Space are suggested where available.') }
    if ($Analysis.MouseX -or $Analysis.MouseY) {
        $lines.Add('Mouse position/movement is used. GSG trackball in Mouse mode is suggested; adjust sensitivity after testing. Spinner selection is manual because it conflicts with the keypad.')
        if ($Target -ne 'go' -or (Get-SfdControllerMapping $Mapping).TrackballMode -ne 'mouse') { $lines.Add('REVIEW: Pointer movement is not covered by the suggested trackball mode on this target/profile. External mouse or game changes may be needed.') }
    }
    foreach($warning in @($Analysis.Warnings)) { $lines.Add('REVIEW: '+$warning) }
    foreach($note in @($Analysis.Notes)) { $lines.Add('INFO: '+$note) }
    foreach($combo in @($Analysis.Combinations)) {
        $lines.Add('COMBINATION: '+($combo.Keys -join ' + ')+' held together at '+$combo.File+':'+$combo.Line+'. Check that the assigned buttons can be pressed together; opposite D-pad directions need an extra button.')
    }
    foreach($group in $missing) { $lines.Add('UNASSIGNED: '+(($group.Group.Key | Select-Object -Unique) -join ' or ')+' at '+$group.Group[0].File+':'+$group.Group[0].Line) }
    $lines.Add(''); $lines.Add('Source evidence (key, input type, location, BASIC statement):')
    foreach($finding in @($Analysis.Findings)) { $lines.Add("$($finding.Key) | $($finding.Kind) | $($finding.File):$($finding.Line)`r`n  $($finding.Evidence)") }
    $lines -join "`r`n"
}
