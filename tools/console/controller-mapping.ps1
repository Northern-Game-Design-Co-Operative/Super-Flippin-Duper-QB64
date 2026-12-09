. (Join-Path $PSScriptRoot 'desktop-theme.ps1')
# One shared catalogue for the Windows UI and the Linux/Android builder.
$script:ControllerSchema = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'controller-mapping.json') -Raw | ConvertFrom-Json
. (Join-Path $PSScriptRoot 'control-analysis.ps1')

function Get-SfdControllerMapping($Mapping) {
    $result = [ordered]@{}
    foreach ($inputSpec in $script:ControllerSchema.inputs) { $result[$inputSpec.id] = $inputSpec.default }
    foreach ($setting in $script:ControllerSchema.settings) { $result[$setting.id] = $setting.default }
    foreach ($light in $script:ControllerSchema.lights) { $result[$light.id] = $light.default }
    foreach ($setting in $script:ControllerSchema.autoFire) { $result[$setting.id] = $setting.default }
    if ($null -eq $Mapping) { return $result }
    if ($Mapping -is [Collections.IDictionary]) { $names = @($Mapping.Keys) }
    elseif ($Mapping -is [pscustomobject]) { $names = @($Mapping.PSObject.Properties | ForEach-Object { $_.Name }) }
    else { throw 'Controller mapping must be an object of buttons and keys.' }
    foreach ($name in $names) {
        if ($name -cnotin @($result.Keys)) { throw "Unknown controller button: $name" }
        $key = $Mapping.$name
        $setting = @(@($script:ControllerSchema.settings) + @($script:ControllerSchema.lights) + @($script:ControllerSchema.autoFire) | Where-Object id -CEQ $name)
        if ($setting.Count -and $setting[0].type -eq 'integer') {
            if (($key -isnot [int] -and $key -isnot [long] -and $key -isnot [bigint]) -or $key -lt $setting[0].min -or $key -gt $setting[0].max) {
                throw "$name must be an integer from $($setting[0].min) to $($setting[0].max)."
            }
            $result[$name] = [int]$key
            continue
        }
        $allowed = if ($setting.Count) { @($setting[0].choices.id) } else { @($script:ControllerSchema.keys.id) }
        if ($key -isnot [string] -or $key -cnotin $allowed) { throw "Unsupported controller key for ${name}: $key" }
        $result[$name] = $key
    }
    if ($result.DpadAutoFireMode -eq 'taps' -and $result.DpadPressDurationMs * $result.DpadAutoFireRate -ge 1000) {
        throw 'DpadPressDurationMs must be shorter than one firing interval (1000 / DpadAutoFireRate).'
    }
    return $result
}

function Get-SfdControllerSummary($Mapping) {
    $normalized = Get-SfdControllerMapping $Mapping
    foreach ($preset in $script:ControllerSchema.presets) {
        $expected = Get-SfdControllerMapping $preset.map
        if (@($normalized.Keys | Where-Object { $_ -notin $script:ControllerSchema.lights.id -and $_ -notin $script:ControllerSchema.autoFire.id -and $normalized[$_] -cne $expected[$_] }).Count -eq 0) { return [string]$preset.name }
    }
    return 'Custom keys'
}

function Get-SfdControllerSettingsPath([string]$Source, [string]$Target) {
    $key = (Get-ConsoleBuildPlan -Source $Source -Target $Target).BuildKey
    Join-Path $script:ConsoleRoot ".build/desktop/controls/$key.json"
}

function Save-SfdControllerMapping([string]$Path, $Mapping) {
    $normalized = Get-SfdControllerMapping $Mapping
    $null = [IO.Directory]::CreateDirectory((Split-Path -Parent $Path))
    $temporary = $Path + '.' + [Guid]::NewGuid().ToString('N') + '.tmp'
    try {
        [IO.File]::WriteAllText($temporary, ($normalized | ConvertTo-Json), [Text.UTF8Encoding]::new($false))
        if ([IO.File]::Exists($Path)) { [IO.File]::Replace($temporary, $Path, [NullString]::Value) }
        else { [IO.File]::Move($temporary, $Path) }
    } finally { if ([IO.File]::Exists($temporary)) { [IO.File]::Delete($temporary) } }
}

function Show-SfdControllerMapping($Owner, $Mapping, [string]$Target, [switch]$ValidateUi, $Analysis) {
    $current = Get-SfdControllerMapping $Mapping
    $dialog = New-Object Windows.Forms.Form
    $dialog.Text = 'Controller mapping'
    $dialog.Font = New-Object Drawing.Font('Consolas', 10)
    $dialog.AutoScaleMode = 'Font'; $dialog.StartPosition = 'CenterParent'
    $dialog.ClientSize = New-Object Drawing.Size(660, 680)
    $dialog.MinimumSize = New-Object Drawing.Size(620, 570)
    $layout = New-Object Windows.Forms.TableLayoutPanel
    $layout.Dock = 'Fill'; $layout.Padding = New-Object Windows.Forms.Padding(16)
    $layout.ColumnCount = 1; $layout.RowCount = 4
    $null=$layout.RowStyles.Add((New-Object Windows.Forms.RowStyle('Absolute',82)))
    $null=$layout.RowStyles.Add((New-Object Windows.Forms.RowStyle('Absolute',42)))
    $null=$layout.RowStyles.Add((New-Object Windows.Forms.RowStyle('Percent',100)))
    $null=$layout.RowStyles.Add((New-Object Windows.Forms.RowStyle('Absolute',48)))
    $dialog.Controls.Add($layout)
    $intro = New-Object Windows.Forms.Label
    $intro.Text = "Review suggested controls and source evidence on the Analysis tab. Save, compile, then install.`nSeveral controls can share a key. Letters are case-sensitive: w and W are separate choices."
    $intro.Dock='Fill'; $layout.Controls.Add($intro,0,0)
    $presetBox = New-Object Windows.Forms.ComboBox
    $presetBox.DropDownStyle='DropDownList'; $presetBox.Dock='Fill'
    $presetBox.AccessibleName='Controller mapping preset'
    foreach ($preset in $script:ControllerSchema.presets) { $null=$presetBox.Items.Add([string]$preset.name) }
    $null=$presetBox.Items.Add('Custom keys'); $presetBox.SelectedItem=Get-SfdControllerSummary $current
    $layout.Controls.Add($presetBox,0,1)
    $tabs = New-Object Windows.Forms.TabControl
    $tabs.Dock='Fill'; $layout.Controls.Add($tabs,0,2)
    $analysisPage=New-Object Windows.Forms.TabPage; $analysisPage.Text='Analysis'
    $analysisPanel=New-Object Windows.Forms.TableLayoutPanel; $analysisPanel.Dock='Fill'; $analysisPanel.ColumnCount=1; $analysisPanel.RowCount=2
    $null=$analysisPanel.RowStyles.Add((New-Object Windows.Forms.RowStyle('Percent',100)))
    $null=$analysisPanel.RowStyles.Add((New-Object Windows.Forms.RowStyle('Absolute',42)))
    $analysisText=New-Object Windows.Forms.TextBox; $analysisText.Multiline=$true; $analysisText.ReadOnly=$true; $analysisText.ScrollBars='Vertical'; $analysisText.WordWrap=$true; $analysisText.Dock='Fill'
    $analysisText.AccessibleName='Detected controls and source evidence'
    $analysisText.Text=Get-SfdAnalysisText $Analysis $current $Target
    $applyAnalysis=New-Object Windows.Forms.Button; $applyAnalysis.Text='Use suggested controls'; $applyAnalysis.AutoSize=$true; $applyAnalysis.Enabled=$null -ne $Analysis
    $analysisPanel.Controls.Add($analysisText,0,0); $analysisPanel.Controls.Add($applyAnalysis,0,1); $analysisPage.Controls.Add($analysisPanel)
    $boxes=@{}; $panels=@{}; $rows=@{}
    $groups=if ($Target -eq 'go') { @('Buttons','Keypad','Trackball / spinner','Motion keys','Smart Lights') } else { @('Buttons') }
    foreach ($group in $groups) {
        $page=New-Object Windows.Forms.TabPage; $page.Text=$group
        $scroll=New-Object Windows.Forms.Panel; $scroll.Dock='Fill'; $scroll.AutoScroll=$true
        $panel=New-Object Windows.Forms.TableLayoutPanel
        $panel.Dock='Top'; $panel.AutoSize=$true; $panel.ColumnCount=2; $panel.Padding=New-Object Windows.Forms.Padding(10)
        $null=$panel.ColumnStyles.Add((New-Object Windows.Forms.ColumnStyle('Absolute',230)))
        $null=$panel.ColumnStyles.Add((New-Object Windows.Forms.ColumnStyle('Percent',100)))
        $scroll.Controls.Add($panel); $page.Controls.Add($scroll); $tabs.TabPages.Add($page)
        $panels[$group]=$panel; $rows[$group]=0
    }
    if ($Target -eq 'go') {
        $lightHelp=New-Object Windows.Forms.Label; $lightHelp.AutoSize=$true
        $lightHelp.MaximumSize=New-Object Drawing.Size(555,0)
        $lightHelp.Text='Leave lights on Automatic to follow your control mappings, or choose On/Off for individual lights. The trackball stays lit while its input is enabled; disable its input on Trackball / spinner to turn it off.'
        $lightHelp.Margin=New-Object Windows.Forms.Padding(0,0,0,10)
        $panels['Smart Lights'].Controls.Add($lightHelp,0,0); $panels['Smart Lights'].SetColumnSpan($lightHelp,2)
        $resetLights=New-Object Windows.Forms.Button; $resetLights.Text='Reset lights to Automatic'; $resetLights.AutoSize=$true
        $panels['Smart Lights'].Controls.Add($resetLights,0,1); $panels['Smart Lights'].SetColumnSpan($resetLights,2)
        $resetLightChoices={ foreach ($light in $script:ControllerSchema.lights) { $boxes[$light.id].SelectedItem=@($boxes[$light.id].Items | Where-Object id -CEQ 'auto')[0] } }
        $resetLights.Add_Click($resetLightChoices)
        $rows['Smart Lights']=2
    }
    $autoBoxes=@{}
    foreach ($spec in $script:ControllerSchema.autoFire) {
        $panel=$panels['Buttons']; $row=$rows['Buttons']
        $label=New-Object Windows.Forms.Label; $label.Text=[string]$spec.label; $label.AutoSize=$true
        $label.Margin=New-Object Windows.Forms.Padding(0,7,0,7)
        if ($spec.type -eq 'integer') {
            $box=New-Object Windows.Forms.NumericUpDown
            $box.Minimum=$spec.min; $box.Maximum=$spec.max; $box.DecimalPlaces=0; $box.Value=$current[$spec.id]
        } else {
            $box=New-Object Windows.Forms.ComboBox; $box.DropDownStyle='DropDownList'
            $box.DisplayMember='label'; $box.ValueMember='id'
            foreach ($choice in $spec.choices) { $null=$box.Items.Add($choice) }
            $box.SelectedItem=@($spec.choices | Where-Object id -CEQ $current[$spec.id])[0]
        }
        $box.Dock='Fill'; $box.AccessibleName=[string]$spec.label
        $panel.Controls.Add($label,0,$row); $panel.Controls.Add($box,1,$row)
        $autoBoxes[$spec.id]=$box; $rows['Buttons']++
    }
    $updateAutoFire={
        $on=$autoBoxes.DpadAutoFire.SelectedItem.id -eq 'on'
        $taps=$autoBoxes.DpadAutoFireMode.SelectedItem.id -eq 'taps'
        foreach ($id in $autoBoxes.Keys) { if ($id -ne 'DpadAutoFire') { $autoBoxes[$id].Enabled=$on } }
        $autoBoxes.DpadPressDurationMs.Enabled=$on -and $taps
        $maximum=if ($taps) { [int][Math]::Ceiling(1000.0 / [int]$autoBoxes.DpadAutoFireRate.Value)-1 } else { 999 }
        if ($autoBoxes.DpadPressDurationMs.Value -gt $maximum) { $autoBoxes.DpadPressDurationMs.Value=$maximum }
        $autoBoxes.DpadPressDurationMs.Maximum=$maximum
        foreach ($spec in $script:ControllerSchema.autoFire) {
            $current[$spec.id]=if ($spec.type -eq 'integer') { [int]$autoBoxes[$spec.id].Value } else { [string]$autoBoxes[$spec.id].SelectedItem.id }
        }
    }
    foreach ($spec in $script:ControllerSchema.autoFire) {
        if ($spec.type -eq 'integer') { $autoBoxes[$spec.id].Add_ValueChanged($updateAutoFire) }
        else { $autoBoxes[$spec.id].Add_SelectedIndexChanged($updateAutoFire) }
    }
    & $updateAutoFire
    $autoHelp=New-Object Windows.Forms.Label; $autoHelp.AutoSize=$true; $autoHelp.MaximumSize=New-Object Drawing.Size(555,0)
    $autoHelp.Text='Simulated taps release between presses; Key repeat keeps the key held. The first press is immediate. Repeat delay applies only before the first repeat. Faster rates shorten the maximum press duration. Save, compile and install to apply.'
    $autoHelp.Margin=New-Object Windows.Forms.Padding(0,8,0,16)
    $panels['Buttons'].Controls.Add($autoHelp,0,$rows['Buttons']); $panels['Buttons'].SetColumnSpan($autoHelp,2); $rows['Buttons']++
    $specs=@($script:ControllerSchema.inputs)
    if ($Target -eq 'go') { $specs+=@($script:ControllerSchema.settings) + @($script:ControllerSchema.lights) }
    foreach ($spec in $specs) {
        if ($Target -ne 'go' -and $spec.goOnly) { continue }
        $isSetting=$null -ne $spec.choices
        $group=if ($spec.group) { [string]$spec.group } elseif ($isSetting) { 'Trackball / spinner' } else { 'Buttons' }
        $panel=$panels[$group]; $row=$rows[$group]
        $label=New-Object Windows.Forms.Label; $label.Text=[string]$spec.label; $label.AutoSize=$true
        $label.Margin=New-Object Windows.Forms.Padding(0,7,0,7)
        $box=New-Object Windows.Forms.ComboBox; $box.DropDownStyle='DropDownList'; $box.Dock='Fill'; $box.MaxDropDownItems=14
        $box.AccessibleName=[string]$spec.label; $box.DisplayMember='label'; $box.ValueMember='id'
        $choices=if ($isSetting) { $spec.choices } else { $script:ControllerSchema.keys }
        foreach ($choice in $choices) { $null=$box.Items.Add($choice) }
        $box.SelectedItem=@($choices | Where-Object id -CEQ $current[$spec.id])[0]
        $panel.Controls.Add($label,0,$row); $panel.Controls.Add($box,1,$row)
        $boxes[$spec.id]=$box; $rows[$group]++
    }
    if ($Target -eq 'go') {
        $notes=@{
            'Buttons'='Home defaults to Exit game and can be remapped. Power and volume remain system controls.'
            'Keypad'='All 12 keypad buttons can be mapped. Choose Keypad + trackball on the Trackball / spinner tab to activate them.'
            'Trackball / spinner'='The GSG firmware enables either the keypad or spinner, not both. Trackball works with either. Mouse modes use the game''s mouse input; speed applies to mouse movement.'
            'Motion keys'='Choose Mapped direction keys for the trackball or spinner to use these assignments. Movement holds a key briefly and releases it automatically when motion stops.'
            'Smart Lights'='Automatic follows your final control mappings, including analysis suggestions: assigned buttons light up, Unassigned buttons stay dark, and keypad/spinner lights follow the active mode. On/Off overrides lighting only. The trackball must stay lit while its input is enabled; choose Disabled on Trackball / spinner to turn that light off. Home, Start, Select, Settings and Credit have no configurable lights on the GSG. Save controls, compile and install to apply.'
        }
        foreach ($group in $groups) {
            $note=New-Object Windows.Forms.Label; $note.Text=$notes[$group]; $note.AutoSize=$true
            $note.MaximumSize=New-Object Drawing.Size(555,0); $note.Margin=New-Object Windows.Forms.Padding(0,15,0,12)
            $panels[$group].Controls.Add($note,0,$rows[$group]); $panels[$group].SetColumnSpan($note,2)
        }
    }
    $buttons=New-Object Windows.Forms.FlowLayoutPanel; $buttons.Dock='Fill'; $buttons.FlowDirection='RightToLeft'
    $save=New-Object Windows.Forms.Button; $save.Text='Save controls'; $save.AutoSize=$true; $save.DialogResult='OK'
    $cancel=New-Object Windows.Forms.Button; $cancel.Text='Cancel'; $cancel.AutoSize=$true; $cancel.DialogResult='Cancel'
    $buttons.Controls.Add($save); $buttons.Controls.Add($cancel); $layout.Controls.Add($buttons,0,3)
    $dialog.AcceptButton=$save; $dialog.CancelButton=$cancel
    $state=@{Applying=$false}
    $presetBox.Add_SelectedIndexChanged({
        if ($presetBox.SelectedIndex -ge $script:ControllerSchema.presets.Count) { return }
        $state.Applying=$true
        try {
            $selected=Get-SfdControllerMapping $script:ControllerSchema.presets[$presetBox.SelectedIndex].map
            foreach ($id in @($current.Keys)) { if ($id -notin $script:ControllerSchema.lights.id -and $id -notin $script:ControllerSchema.autoFire.id) { $current[$id]=$selected[$id] } }
            foreach ($id in $boxes.Keys) { if ($id -notin $script:ControllerSchema.lights.id) { $boxes[$id].SelectedItem=@($boxes[$id].Items | Where-Object id -CEQ $selected[$id])[0] } }
        } finally { $state.Applying=$false }
    })
    foreach ($id in $boxes.Keys) { if ($id -notin $script:ControllerSchema.lights.id) { $boxes[$id].Add_SelectedIndexChanged({ if (-not $state.Applying) { $presetBox.SelectedItem='Custom keys' } }) } }
    $tabs.TabPages.Add($analysisPage)
    $applySuggested={
        $suggested=Get-SfdControllerMapping $Analysis.Mapping
        $state.Applying=$true
        try { foreach($id in $boxes.Keys) { if($id -notin $script:ControllerSchema.lights.id) { $boxes[$id].SelectedItem=@($boxes[$id].Items | Where-Object id -CEQ $suggested[$id])[0] } } }
        finally { $state.Applying=$false }
        $presetBox.SelectedItem='Custom keys'
        foreach($id in $boxes.Keys) { $current[$id]=[string]$boxes[$id].SelectedItem.id }
        $analysisText.Text=Get-SfdAnalysisText $Analysis $current $Target
    }
    $applyAnalysis.Add_Click($applySuggested)
    $tabs.Add_SelectedIndexChanged({
        if($tabs.SelectedTab -eq $analysisPage) {
            foreach($id in $boxes.Keys) { $current[$id]=[string]$boxes[$id].SelectedItem.id }
            $analysisText.Text=Get-SfdAnalysisText $Analysis $current $Target
        }
    })
    Set-SfdQBasicTheme $dialog
    try {
        if ($ValidateUi) {
            $autoBoxes.DpadAutoFire.SelectedItem=@($autoBoxes.DpadAutoFire.Items | Where-Object id -EQ 'off')[0]
            if ($autoBoxes.DpadAutoFireRate.Enabled -or $autoBoxes.DpadPressDurationMs.Enabled) { throw 'OFF must disable timing controls.' }
            $autoBoxes.DpadAutoFire.SelectedItem=@($autoBoxes.DpadAutoFire.Items | Where-Object id -EQ 'on')[0]
            $autoBoxes.DpadAutoFireMode.SelectedItem=@($autoBoxes.DpadAutoFireMode.Items | Where-Object id -EQ 'taps')[0]
            $autoBoxes.DpadAutoFireRate.Value=20; $autoBoxes.DpadPressDurationMs.Value=25
            $autoBoxes.DpadAutoFireRate.Value=60
            if ($current.DpadPressDurationMs -ne 16 -or -not $autoBoxes.DpadPressDurationMs.Enabled) { throw 'Fast rates must shorten tap duration.' }
            $autoBoxes.DpadAutoFireMode.SelectedItem=@($autoBoxes.DpadAutoFireMode.Items | Where-Object id -EQ 'repeat')[0]
            if ($autoBoxes.DpadPressDurationMs.Enabled -or -not $autoBoxes.DpadAutoFireRate.Enabled) { throw 'Key repeat must disable only press duration.' }
            $autoBoxes.DpadRepeatDelayMs.Value=350
            if($Analysis) {
                $boxes.LightA.SelectedItem=@($boxes.LightA.Items | Where-Object id -CEQ 'off')[0]
                & $applySuggested
                if($boxes.A.SelectedItem.id -cne $Analysis.Mapping.A -or $boxes.LightA.SelectedItem.id -ne 'off' -or $analysisText.Text -notmatch 'Source evidence') { throw 'Suggested controls must apply without changing lighting and expose source evidence.' }
            }
            $presetBox.SelectedItem='WASD + Z / X'
            if ($boxes.Left.SelectedItem.id -cne 'a' -or $boxes.A.SelectedItem.id -cne 'z') { throw 'Preset did not update controller keys.' }
            if ($current.DpadAutoFire -ne 'on' -or $current.DpadAutoFireRate -ne 60 -or $current.DpadRepeatDelayMs -ne 350) { throw 'Presets and analysis must preserve auto firing.' }
            $presetBox.SelectedItem='Arrows + Space / B / X / Y'
            if ($boxes.Left.SelectedItem.id -cne 'left' -or $boxes.A.SelectedItem.id -cne 'space' -or $boxes.B.SelectedItem.id -cne 'upper_b' -or $boxes.X.SelectedItem.id -cne 'upper_x' -or $boxes.Y.SelectedItem.id -cne 'upper_y') { throw 'Letter-button preset did not update controller keys.' }
            $boxes.B.SelectedItem=@($script:ControllerSchema.keys | Where-Object id -CEQ 'return')[0]
            if ($presetBox.SelectedItem -ne 'Custom keys') { throw 'Editing a key must select Custom keys.' }
            if ($Target -eq 'go') {
                if ($boxes.Count -ne 63 -or $tabs.TabPages.Count -ne 6) { throw 'Go must expose 35 inputs, five motion settings, 23 Smart Lights and analysis.' }
                $boxes.LightA.SelectedItem=@($boxes.LightA.Items | Where-Object id -CEQ 'off')[0]
                $presetBox.SelectedItem='WAV Raiders / Default'
                if ($boxes.LightA.SelectedItem.id -ne 'off') { throw 'Changing key presets must preserve Smart Lights.' }
                & $resetLightChoices
                if ($boxes.LightA.SelectedItem.id -ne 'auto') { throw 'Reset lights must restore Automatic.' }
                if ($env:SFD_QB64_LIGHTS_CAPTURE) {
                    $dialog.ShowInTaskbar=$false; $dialog.Opacity=0; $dialog.Show(); $tabs.SelectedIndex=4; $dialog.PerformLayout()
                    $capture=[Drawing.Bitmap]::new($dialog.Width,$dialog.Height)
                    try { $dialog.DrawToBitmap($capture,[Drawing.Rectangle]::new(0,0,$dialog.Width,$dialog.Height)); $capture.Save($env:SFD_QB64_LIGHTS_CAPTURE,[Drawing.Imaging.ImageFormat]::Png) }
                    finally { $capture.Dispose(); $dialog.Hide() }
                }
            }
            if ($Target -in @('iircade','chromecast') -and $boxes.Count -ne 14) { throw 'Android targets must show fourteen gamepad controls.' }
            if($Analysis -and $env:SFD_QB64_ANALYSIS_CAPTURE) {
                $dialog.ShowInTaskbar=$false; $dialog.Opacity=0; $dialog.Show(); $tabs.SelectedTab=$analysisPage; $dialog.PerformLayout()
                $capture=[Drawing.Bitmap]::new($dialog.Width,$dialog.Height)
                try { $dialog.DrawToBitmap($capture,[Drawing.Rectangle]::new(0,0,$dialog.Width,$dialog.Height)); $capture.Save($env:SFD_QB64_ANALYSIS_CAPTURE,[Drawing.Imaging.ImageFormat]::Png) }
                finally { $capture.Dispose(); $dialog.Hide() }
            }
            if ($env:SFD_QB64_DPAD_CAPTURE -and $Target -eq 'go') {
                $autoBoxes.DpadAutoFireRate.Value=20
                $autoBoxes.DpadAutoFireMode.SelectedItem=@($autoBoxes.DpadAutoFireMode.Items | Where-Object id -EQ 'taps')[0]
                $autoBoxes.DpadPressDurationMs.Value=25; $autoBoxes.DpadRepeatDelayMs.Value=0
                $dialog.ShowInTaskbar=$false; $dialog.Opacity=0; $dialog.Show(); $tabs.SelectedIndex=0; $dialog.PerformLayout()
                $capture=[Drawing.Bitmap]::new($dialog.Width,$dialog.Height)
                try { $dialog.DrawToBitmap($capture,[Drawing.Rectangle]::new(0,0,$dialog.Width,$dialog.Height)); $capture.Save($env:SFD_QB64_DPAD_CAPTURE,[Drawing.Imaging.ImageFormat]::Png) }
                finally { $capture.Dispose(); $dialog.Hide() }
            }
            return
        }
        if ($dialog.ShowDialog($Owner) -ne 'OK') { return $null }
        & $updateAutoFire
        foreach ($id in $boxes.Keys) { $current[$id]=[string]$boxes[$id].SelectedItem.id }
        return (Get-SfdControllerMapping $current)
    } finally { $dialog.Dispose() }
}
