param([string]$Source, [switch]$ValidateUi)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[Windows.Forms.Application]::EnableVisualStyles()
. (Join-Path $PSScriptRoot 'desktop-common.ps1')
. (Join-Path $PSScriptRoot 'gsg-tools.ps1')
. (Join-Path $PSScriptRoot 'gsg-desktop.ps1')
$script:artwork = @{}
$script:controllerMapping = Get-SfdControllerMapping
$script:controllerError = ''
$script:tips = New-Object Windows.Forms.ToolTip
$script:tips.AutoPopDelay = 20000
$script:tips.InitialDelay = 450
$script:tips.ReshowDelay = 100
$script:tips.ShowAlways = $true

$script:buildProcess = $null
$script:runFolder = $null
$script:logPath = $null
$script:lastResult = $null
$script:assetOverride = ''
$script:buildStarted = $null

$form = New-Object Windows.Forms.Form
$form.Text = 'Super Flippin Duper QB64'
$iconPath = Join-Path $script:ConsoleRoot 'source/qb64.ico'
if (Test-Path -LiteralPath $iconPath) { $form.Icon = New-Object Drawing.Icon($iconPath) }
$form.ClientSize = New-Object Drawing.Size(880, 980)
$form.MinimumSize = New-Object Drawing.Size(860, 775)
$form.StartPosition = 'CenterScreen'
$form.Font = New-Object Drawing.Font('Consolas', 10)
$form.AutoScaleMode = 'Font'
$form.BackColor = [Drawing.Color]::FromArgb(0,0,170)

$layout = New-Object Windows.Forms.TableLayoutPanel
$layout.Dock = 'Fill'
$layout.Padding = New-Object Windows.Forms.Padding(24)
$layout.AutoScroll = $true
$layout.ColumnCount = 1
$layout.RowCount = 15
for ($i = 0; $i -lt $layout.RowCount; $i++) {
    $style = New-Object Windows.Forms.RowStyle
    if ($i -eq 13) { $style.SizeType = 'Percent'; $style.Height = 100 }
    else { $style.SizeType = 'AutoSize' }
    $null = $layout.RowStyles.Add($style)
}
$form.Controls.Add($layout)

function New-TextLabel([string]$Text) {
    $control = New-Object Windows.Forms.Label
    $control.Text = $Text
    $control.AutoSize = $true
    $control.Margin = New-Object Windows.Forms.Padding(0, 4, 0, 8)
    return $control
}
function New-ActionButton([string]$Text, [int]$Width = 145) {
    $control = New-Object Windows.Forms.Button
    $control.Text = $Text
    $control.Size = New-Object Drawing.Size($Width, 36)
    $control.Margin = New-Object Windows.Forms.Padding(0, 0, 8, 6)
    return $control
}
function New-FlowRow {
    $control = New-Object Windows.Forms.FlowLayoutPanel
    $control.AutoSize = $true
    $control.Dock = 'Fill'
    $control.WrapContents = $true
    $control.Margin = New-Object Windows.Forms.Padding(0, 0, 0, 6)
    return $control
}

$heading = New-TextLabel 'Make a console game'
$heading.Font = New-Object Drawing.Font('Consolas', 20, [Drawing.FontStyle]::Bold)
$layout.Controls.Add($heading, 0, 0)
$layout.Controls.Add((New-TextLabel 'Open your BASIC program, choose where it will run, and compile.'), 0, 1)

$sourceRow = New-FlowRow
$sourceRow.Controls.Add((New-TextLabel '1  Source'))
$sourceBox = New-Object Windows.Forms.TextBox
$sourceBox.ReadOnly = $true
$sourceBox.Width = 570
$sourceBox.AccessibleName = 'BASIC source file'
$sourceBox.Margin = New-Object Windows.Forms.Padding(14, 2, 8, 0)
$sourceRow.Controls.Add($sourceBox)
$browse = New-ActionButton 'Open .bas...' 130
$sourceRow.Controls.Add($browse)
$layout.Controls.Add($sourceRow, 0, 2)

$demoRow = New-FlowRow
$demoRow.Controls.Add((New-TextLabel 'Try a demo:'))
$raiders = New-ActionButton 'WAV Raiders'
$visualizer = New-ActionButton 'MP3 Visualizer'
$ants = New-ActionButton "Langton's Ants"
$smoke = New-ActionButton 'Simple test'
$snake = New-ActionButton 'Snake'
$nishikihebi = New-ActionButton 'Nishikihebi'
$zombies = New-ActionButton 'Box Zombies'
$defender = New-ActionButton 'Galactic Defender' 160
$mines = New-ActionButton 'Lineup Minesweeper' 175
$rally = New-ActionButton 'Desert Rally'
foreach ($control in @($raiders, $visualizer, $ants, $smoke, $snake, $nishikihebi, $zombies, $defender, $mines, $rally)) { $demoRow.Controls.Add($control) }
$layout.Controls.Add($demoRow, 0, 3)

$targetRow = New-FlowRow
$targetRow.Controls.Add((New-TextLabel '2  Target'))
$targetBox = New-Object Windows.Forms.ComboBox
$targetBox.DropDownStyle = 'DropDownList'
$targetBox.Width = 255
$targetBox.Margin = New-Object Windows.Forms.Padding(14, 2, 18, 0)
$null = $targetBox.Items.Add('GameStation Go (GSG)')
$null = $targetBox.Items.Add('iiRcade')
$null = $targetBox.Items.Add('Chromecast with Google TV')
$targetBox.SelectedIndex = 0
$targetBox.AccessibleName = 'Compilation target'
$targetRow.Controls.Add($targetBox)
$optionsButton = New-ActionButton 'Build options...' 150
$targetRow.Controls.Add($optionsButton)
$shareCompilerButton = New-ActionButton 'Share compiler...' 160
$targetRow.Controls.Add($shareCompilerButton)
$layout.Controls.Add($targetRow, 0, 4)

$nameRow = New-FlowRow
$nameRow.Controls.Add((New-TextLabel 'Game name'))
$nameBox = New-Object Windows.Forms.TextBox
$nameBox.Width = 430
$nameBox.AccessibleName = 'Game name (GSG filename or Android launcher label)'
$nameBox.Margin = New-Object Windows.Forms.Padding(14, 2, 8, 0)
$nameBox.Tag = ''
$nameRow.Controls.Add($nameBox)
$layout.Controls.Add($nameRow, 0, 5)

$controlsPanel = New-FlowRow
$controlsPanel.Controls.Add((New-TextLabel '3  Controls'))
$controlsButton = New-ActionButton 'Configure controls...' 185
$controlsButton.AccessibleName = 'Configure controller mapping'
$controlsSummary = New-TextLabel (Get-SfdControllerSummary $script:controllerMapping)
$controlsSummary.MaximumSize = New-Object Drawing.Size(420, 0)
$controlsPanel.Controls.Add($controlsButton); $controlsPanel.Controls.Add($controlsSummary)
$analyzeAgain=New-ActionButton 'Reanalyze' 105
$analyzeAgain.AccessibleName='Reanalyze BASIC controls and compatibility'
$script:tips.SetToolTip($analyzeAgain,'Scan controls and compatibility in the source and included files again. Saved controls are preserved. Review red compatibility warnings in the log and input evidence in Configure controls > Analysis.')
$controlsPanel.Controls.Add($analyzeAgain)
$layout.Controls.Add($controlsPanel, 0, 6)

$optionsPanel = New-Object Windows.Forms.TableLayoutPanel
$optionsPanel.AutoSize = $true
$optionsPanel.Dock = 'Fill'
$optionsPanel.ColumnCount = 1
$optionsPanel.Visible = $false
$assetPanel = New-Object Windows.Forms.TableLayoutPanel
$assetPanel.AutoSize = $true
$assetPanel.Dock = 'Fill'
$assetPanel.ColumnCount = 1
$assetRow = New-FlowRow
$assetRow.Controls.Add((New-TextLabel 'Game files'))
$assetsBox = New-Object Windows.Forms.TextBox
$assetsBox.ReadOnly = $true
$assetsBox.Width = 430
$assetsBox.AccessibleName = 'Assets folder'
$assetRow.Controls.Add($assetsBox)
$chooseAssets = New-ActionButton 'Choose folder...' 135
$autoAssets = New-ActionButton 'Automatic' 110
$assetRow.Controls.Add($chooseAssets)
$assetRow.Controls.Add($autoAssets)
$assetPanel.Controls.Add($assetRow)
$distroRow = New-FlowRow
$distroRow.Controls.Add((New-TextLabel 'WSL distribution:'))
$distroBox = New-Object Windows.Forms.TextBox
$distroBox.Width = 260
$distroBox.Text = $env:QB64_WSL_DISTRO
$distroBox.AccessibleName = 'WSL distribution (blank installs Debian 12 automatically)'
$distroRow.Controls.Add($distroBox)
$distroRow.Controls.Add((New-TextLabel '(blank: automatic Debian 12)'))
$setupButton = New-ActionButton 'Prepare tools' 145
$distroRow.Controls.Add($setupButton)
$optionsPanel.Controls.Add($distroRow)
$jobsRow = New-FlowRow
$jobsRow.Controls.Add((New-TextLabel 'Compilation workers:'))
$jobsBox = New-Object Windows.Forms.ComboBox
$jobsBox.Width = 150; $jobsBox.DropDownStyle = 'DropDownList'
$jobsBox.Items.Add('Automatic') | Out-Null
1..64 | ForEach-Object { $jobsBox.Items.Add([string]$_) | Out-Null }
$jobsBox.SelectedIndex = 0; $jobsBox.AccessibleName = 'Compilation workers'
$jobsRow.Controls.Add($jobsBox)
$jobsRow.Controls.Add((New-TextLabel 'Automatic balances CPU and available memory.'))
$optionsPanel.Controls.Add($jobsRow)
$layout.Controls.Add($optionsPanel, 0, 7)

$assetHint = New-TextLabel 'Choose the folder containing your sounds, images and other game files.'
$assetHint.MaximumSize = New-Object Drawing.Size(805, 0)
$assetPanel.Controls.Add($assetHint)
$dependencyRow=New-FlowRow
$dependencyButton=New-ActionButton 'Check dependencies...' 190
$dependencySummary=New-TextLabel 'Find missing files and paths that may need attention.'
$dependencySummary.MaximumSize=New-Object Drawing.Size(540,0)
$dependencyRow.Controls.Add($dependencyButton);$dependencyRow.Controls.Add($dependencySummary)
$assetPanel.Controls.Add($dependencyRow)
$compatibilityBanner=New-Object Windows.Forms.TextBox
$compatibilityBanner.Multiline=$true;$compatibilityBanner.ReadOnly=$true;$compatibilityBanner.ScrollBars='Vertical';$compatibilityBanner.Dock='Top';$compatibilityBanner.Height=65;$compatibilityBanner.Visible=$false
$compatibilityBanner.AccessibleName='Compatibility warnings - review before building'
$assetPanel.Controls.Add($compatibilityBanner)
$layout.Controls.Add($assetPanel, 0, 8)
$outputRow = New-FlowRow
$outputRow.Controls.Add((New-TextLabel 'Save to'))
$destinationBox = New-Object Windows.Forms.TextBox
$destinationBox.ReadOnly = $true
$destinationBox.Width = 560
$destinationBox.AccessibleName = 'Output directory and filename'
$destinationBox.Margin = New-Object Windows.Forms.Padding(14, 2, 8, 0)
$outputRow.Controls.Add($destinationBox)
$saveAs = New-ActionButton 'Save as...' 130
$outputRow.Controls.Add($saveAs)
$deliveryPanel = New-Object Windows.Forms.TableLayoutPanel
$deliveryPanel.AutoSize=$true; $deliveryPanel.Dock='Fill'; $deliveryPanel.ColumnCount=1
$deliveryRow=New-FlowRow
$deliveryRow.Controls.Add((New-TextLabel '4  Destination'))
$deliveryBox=New-Object Windows.Forms.ComboBox
$deliveryBox.DropDownStyle='DropDownList'; $deliveryBox.Width=250
$deliveryBox.Items.AddRange(@('Save game ZIP','Install on SD card','Share game installer ZIP')); $deliveryBox.SelectedIndex=0
$deliveryBox.AccessibleName='Package or device delivery option'
$imageButton=New-ActionButton 'GSG menu images...' 180
$deliveryRow.Controls.Add($deliveryBox); $deliveryRow.Controls.Add($imageButton)
$deliveryHint=New-TextLabel 'Save a game ZIP for manual installation. Menu images are optional.'
$deliveryHint.MaximumSize=New-Object Drawing.Size(790,0)
$deviceRow=New-FlowRow
$deviceRow.Controls.Add((New-TextLabel 'Chromecast'))
$deviceBox=New-Object Windows.Forms.ComboBox
$deviceBox.Width=330; $deviceBox.DropDownStyle='DropDown'; $deviceBox.AccessibleName='Paired Chromecast serial or IP address and debugging port'
$refreshDevices=New-ActionButton 'Refresh devices' 145
$deviceRow.Controls.Add($deviceBox); $deviceRow.Controls.Add($refreshDevices)
$deviceRow.Visible=$false
$deliveryPanel.Controls.Add($deliveryRow); $deliveryPanel.Controls.Add($deliveryHint); $deliveryPanel.Controls.Add($deviceRow); $deliveryPanel.Controls.Add($outputRow)
$layout.Controls.Add($deliveryPanel, 0, 9)
$actionRow = New-FlowRow
$compile = New-ActionButton 'Compile' 180
$compile.Font = New-Object Drawing.Font('Consolas', 11, [Drawing.FontStyle]::Bold)
$compile.Enabled = $false
$openOutput = New-ActionButton 'Open package folder' 180
$openOutput.Enabled = $false
$testHelp = New-ActionButton 'How to test' 130
foreach ($control in @($compile, $openOutput, $testHelp)) { $actionRow.Controls.Add($control) }
$layout.Controls.Add($actionRow, 0, 10)

$status = New-TextLabel 'Ready when you are.'
$status.MaximumSize = New-Object Drawing.Size(805, 0)
$status.Font = New-Object Drawing.Font('Consolas', 10, [Drawing.FontStyle]::Bold)
$layout.Controls.Add($status, 0, 11)
$progressBar = New-Object Windows.Forms.ProgressBar
$progressBar.Dock = 'Fill'
$progressBar.Height = 20
$progressBar.Margin = New-Object Windows.Forms.Padding(0, 0, 0, 10)
$progressBar.AccessibleName = 'Current build stage progress'
$layout.Controls.Add($progressBar, 0, 12)
$details = New-Object Windows.Forms.RichTextBox
$details.Multiline = $true
$details.ReadOnly = $true
$details.ScrollBars = 'Vertical'
$details.WordWrap = $true
$details.Dock = 'Fill'
$details.Font = New-Object Drawing.Font('Consolas', 9)
$details.BackColor = [Drawing.Color]::FromArgb(0, 0, 128)
$details.AccessibleName = 'Build details'
$details.DetectUrls = $false
$details.Add_TextChanged({
    # Keep warnings red both on file selection and when the build log is tailed.
    $savedStart=$details.SelectionStart; $savedLength=$details.SelectionLength
    $details.SelectAll(); $details.SelectionColor=[Drawing.Color]::White
    foreach($warning in [regex]::Matches($details.Text,'(?m)^.*WARNING \[[^\r\n]*')) {
        $details.Select($warning.Index,$warning.Length); $details.SelectionColor=[Drawing.Color]::FromArgb(255,85,85)
    }
    $details.Select($savedStart,$savedLength)
    if(-not $savedLength) { $details.SelectionColor=[Drawing.Color]::White }
})
$layout.Controls.Add($details, 0, 13)
# Create the native rich-text control before its first report is assigned, so
# TextChanged formatting also works before the form is shown (and in self-tests).
$null=$details.Handle
$footer = New-TextLabel 'First compile installs Debian 12 and required tools automatically. Internet, administrator approval and a Windows restart may be needed.'
$footer.Font = New-Object Drawing.Font('Consolas', 9)
$footer.MaximumSize = New-Object Drawing.Size(805,0)
$layout.Controls.Add($footer, 0, 14)
Set-SfdQBasicTheme $form

function Get-SelectedTarget {
    switch ($targetBox.SelectedIndex) {
        0 { return 'go' }
        1 { return 'iircade' }
        2 { return 'chromecast' }
        default { throw 'Choose a compilation target.' }
    }
}
function Get-SelectedBuildPlan {
    if ($script:analysisBusy) { throw 'Please wait for control analysis to finish.' }
    if($script:analysisFailure) {throw 'Analysis did not finish. Reanalyze successfully before compiling.'}
    if ($script:controllerError) { throw $script:controllerError }
    $target = Get-SelectedTarget
    $name = $nameBox.Text
    if ($sourceBox.Text -and $target -eq 'go') {
        $nameError = Get-GoGameNameError $name
        if ($nameError) { throw $nameError }
    }
    $delivery=if ($target -eq 'go') { @('package','sd','bundle')[$deliveryBox.SelectedIndex] } elseif ($target -eq 'chromecast' -and $deliveryBox.SelectedIndex -eq 1) { 'device' } else { 'package' }
    $device=if ($delivery -eq 'device') { $deviceBox.Text.Trim() } else { '' }
    Get-ConsoleBuildPlan -Source $sourceBox.Text -Target $target -Assets $script:assetOverride -Name $name -OutputFile $destinationBox.Text -RequireOutput -Overwrite -Delivery $delivery -SdCard $destinationBox.Text -Artwork $script:artwork -Controls $script:controllerMapping -Device $device
}
function Restore-ControllerMapping {
    $script:controllerMapping = if($script:controlAnalysis) { Get-SfdControllerMapping $script:controlAnalysis.Mapping } else { Get-SfdControllerMapping }
    $script:controllerError = ''
    $script:controlsSaved=$false
    if ($sourceBox.Text -and (Test-Path -LiteralPath $sourceBox.Text -PathType Leaf)) {
        try {
            $settings = Get-SfdControllerSettingsPath $sourceBox.Text (Get-SelectedTarget)
            if (Test-Path -LiteralPath $settings) {
                $script:controllerMapping = Get-SfdControllerMapping (Get-Content -LiteralPath $settings -Raw | ConvertFrom-Json)
                $script:controlsSaved=$true
            }
        } catch { $script:controllerError = 'Saved controls could not be loaded. Open Configure controls and save a valid mapping. ' + $_.Exception.Message }
    }
    Update-ControlSummary
}
function Refresh-Selection {
    if ($script:analysisBusy) { return }
    $script:lastResult = $null
    $openOutput.Enabled = $false
    try {
        $plan = Get-ConsoleBuildPlan -Source $sourceBox.Text -Target (Get-SelectedTarget) -Assets $script:assetOverride
        if ($plan.Generator) {
            $assetHint.Text = 'Demo artwork and sound will be prepared automatically.'
            $assetsBox.Text = '(generated automatically)'
        } elseif ($plan.Assets) {
            $assetHint.Text = 'The whole folder is included. In BASIC use paths inside it, such as sounds/theme.mp3.'
            $assetsBox.Text = $plan.Assets
        } else {
            $assetHint.Text = if ($plan.Target -eq 'go') {
                'Sound files named directly in BASIC are found automatically. Use Choose folder for other game files.'
            } else {
                'If your game uses MP3s, images or other files, select their folder with Choose folder.'
            }
            $assetsBox.Text = '(none)'
        }
        $null = Get-SelectedBuildPlan
        $compile.Enabled = $true
        $status.Text = 'Ready to compile.'
    } catch {
        $compile.Enabled = $false
        $status.Text = $_.Exception.Message
    }
}
function Select-Source([string]$Path) {
    Stop-ControlAnalysis
    $script:controlAnalysis=$null
    $sourceBox.Text = $Path
    Restore-ControllerMapping
    $script:assetOverride = ''
    $script:artwork = @{}
    try {
        $key=(Get-ConsoleBuildPlan -Source $Path).BuildKey
        $settings=Join-Path $script:ConsoleRoot ".build/desktop/artwork/$key/images.json"
        if (Test-Path -LiteralPath $settings) {
            $saved=Get-Content -LiteralPath $settings -Raw | ConvertFrom-Json
            foreach ($spec in $script:GsgArtSpecs) { if ($saved.($spec.Key)) { $script:artwork[$spec.Key]=$saved.($spec.Key) } }
        }
    } catch { }
    $imageButton.Text="Menu images ($($script:artwork.Count))..."
    $destinationBox.Text = ''
    $sourceName = [IO.Path]::GetFileNameWithoutExtension($Path)
    $nameBox.Text = if ((Get-SelectedTarget) -eq 'go') { Get-DefaultGoGameName $sourceName } else { $sourceName }
    Refresh-Selection
    Start-ControlAnalysis
    if($ValidateUi) { Wait-ControlAnalysisForTest }
}
function Set-BuildBusy([bool]$Busy) {
    foreach ($control in @($browse, $raiders, $ants, $smoke, $snake, $nishikihebi, $zombies, $defender, $mines, $rally, $targetBox, $nameBox, $controlsPanel, $optionsButton, $optionsPanel, $assetPanel, $compile, $saveAs, $deliveryPanel, $shareCompilerButton)) {
        $control.Enabled = -not $Busy
    }
    $form.UseWaitCursor = $Busy
    $testHelp.Enabled=-not $Busy
    if($Busy) { $openOutput.Enabled=$false }
    if (-not $Busy) {
        try {
            $null = Get-SelectedBuildPlan
            $compile.Enabled = $true
        } catch { $compile.Enabled = $false }
    }
}
. (Join-Path $PSScriptRoot 'control-analysis-desktop.ps1')
. (Join-Path $PSScriptRoot 'dependencies-desktop.ps1')
$dependencyButton.Add_Click({
    try {
        $plan=Get-ConsoleBuildPlan -Source $sourceBox.Text -Target (Get-SelectedTarget) -Assets $script:assetOverride
        Show-SfdDependencies $form $plan
    } catch {[Windows.Forms.MessageBox]::Show($form,$_.Exception.Message,'Game dependencies','OK','Error')}
})
$analyzeAgain.Add_Click({ Start-ControlAnalysis })

$browse.Add_Click({
    $dialog = New-Object Windows.Forms.OpenFileDialog
    $dialog.Title = 'Open the main BASIC source file'
    $dialog.Filter = 'QB64 BASIC programs (*.bas)|*.bas'
    if ($sourceBox.Text) { $dialog.InitialDirectory = Split-Path -Parent $sourceBox.Text }
    if ($dialog.ShowDialog($form) -eq 'OK') { Select-Source $dialog.FileName }
    $dialog.Dispose()
})
$raiders.Add_Click({ Select-Source (Join-Path $script:ConsoleRoot 'tools/console/demos/wav-raiders/wav-raiders.bas') })
$visualizer.Add_Click({ Select-Source (Join-Path $script:ConsoleRoot 'tools/console/demos/mp3-visualizer/mp3-visualizer.bas') })
$ants.Add_Click({ Select-Source (Join-Path $script:ConsoleRoot 'tools/console/demos/langtons-ants/ants-console.bas') })
$smoke.Add_Click({ Select-Source (Join-Path $script:ConsoleRoot 'tools/console/smoke.bas') })
$snake.Add_Click({ Select-Source (Join-Path $script:ConsoleRoot 'tools/console/demos/snake/snake.bas') })
$nishikihebi.Add_Click({ Select-Source (Join-Path $script:ConsoleRoot 'tools/console/demos/nishikihebi/nishikihebi.bas') })
$zombies.Add_Click({ Select-Source (Join-Path $script:ConsoleRoot 'tools/console/demos/box-zombies/box-zombies.bas') })
$defender.Add_Click({ Select-Source (Join-Path $script:ConsoleRoot 'tools/console/demos/galactic-defender/galactic-defender.bas') })
$mines.Add_Click({ Select-Source (Join-Path $script:ConsoleRoot 'tools/console/demos/lineup-minesweeper/lineup-minesweeper.bas') })
$rally.Add_Click({ Select-Source (Join-Path $script:ConsoleRoot 'tools/console/demos/desert-rally/desert-rally.bas') })
$targetBox.Add_SelectedIndexChanged({
    $script:controlAnalysis=$null
    Restore-ControllerMapping
    $nameRow.Visible = $true
    $deliveryRow.Visible = (Get-SelectedTarget) -ne 'iircade'
    $deliveryHint.Visible = (Get-SelectedTarget) -ne 'iircade'
    $imageButton.Visible = (Get-SelectedTarget) -eq 'go'
    $deliveryBox.Items.Clear()
    if ((Get-SelectedTarget) -eq 'go') { $deliveryBox.Items.AddRange(@('Save game ZIP','Install on SD card','Share game installer ZIP')) }
    elseif ((Get-SelectedTarget) -eq 'chromecast') { $deliveryBox.Items.AddRange(@('Save APK','Install and run on Chromecast')) }
    else { $null=$deliveryBox.Items.Add('Save APK') }
    $deliveryBox.SelectedIndex=0; $saveAs.Text='Save as...'
    $destinationBox.Text = ''
    Refresh-Selection
    Start-ControlAnalysis
    if($ValidateUi) { Wait-ControlAnalysisForTest }
})
$nameBox.Add_KeyPress({
    param($sender, $eventArgs)
    if ((Get-SelectedTarget) -eq 'go' -and -not [char]::IsControl($eventArgs.KeyChar) -and
        [string]$eventArgs.KeyChar -match $script:GoNameForbiddenCharacters) {
        $eventArgs.Handled = $true
        $status.Text = $script:GoNameForbiddenMessage
    }
})
$nameBox.Add_TextChanged({
    if ((Get-SelectedTarget) -eq 'go' -and $nameBox.Text -match $script:GoNameForbiddenCharacters) {
        $previous = [string]$nameBox.Tag
        $caret = [Math]::Min($nameBox.SelectionStart, $previous.Length)
        $nameBox.Text = $previous
        $nameBox.SelectionStart = $caret
        $status.Text = $script:GoNameForbiddenMessage
        return
    }
    $nameBox.Tag = $nameBox.Text
    Refresh-Selection
})
$saveAs.Add_Click({
    if ((Get-SelectedTarget) -eq 'go' -and $deliveryBox.SelectedIndex -eq 1) {
        $picker=New-Object Windows.Forms.FolderBrowserDialog
        $picker.Description='Select the SD-card root containing Games and bin, for example E:\'; $picker.ShowNewFolderButton=$false
        try {
            if ($picker.ShowDialog($form) -eq 'OK') {
                $null=Get-GsgCard $picker.SelectedPath; $destinationBox.Text=$picker.SelectedPath; Refresh-Selection
            }
        } catch { $null=[Windows.Forms.MessageBox]::Show($form,$_.Exception.Message,'SD card cannot be used','OK','Warning') }
        finally { $picker.Dispose() }
        return
    }
    $dialog = New-Object Windows.Forms.SaveFileDialog
    $dialog.Title = 'Choose the output directory and filename'
    $dialog.CheckPathExists = $true
    $dialog.OverwritePrompt = $false # Confirm on Compile, including subsequent builds.
    if ((Get-SelectedTarget) -eq 'go') { $dialog.Filter = 'GSG package (*.zip)|*.zip'; $dialog.DefaultExt = 'zip' }
    else { $dialog.Filter = 'Android package (*.apk)|*.apk'; $dialog.DefaultExt = 'apk' }
    if ($destinationBox.Text) { $dialog.FileName = $destinationBox.Text }
    elseif ($sourceBox.Text) { $dialog.FileName = [IO.Path]::GetFileNameWithoutExtension($sourceBox.Text) + '.' + $dialog.DefaultExt }
    if ($dialog.ShowDialog($form) -eq 'OK') { $destinationBox.Text = $dialog.FileName; Refresh-Selection }
    $dialog.Dispose()
})
$deliveryBox.Add_SelectedIndexChanged({
    if ($deliveryBox.SelectedIndex -lt 0) { return }
    $destinationBox.Text=''
    $isGo=(Get-SelectedTarget) -eq 'go'
    $toDevice=(Get-SelectedTarget) -eq 'chromecast' -and $deliveryBox.SelectedIndex -eq 1
    $deviceRow.Visible=$toDevice; $outputRow.Visible=-not $toDevice
    if (-not $isGo) {
        $saveAs.Text='Save as...'
        $compile.Text=if ($toDevice) { 'Compile + run on TV' } else { 'Compile' }
        $deliveryHint.Text=if ($toDevice) { 'Select a paired device or enter IP:port from Wireless debugging. Builds install and launch on that TV; updates preserve saves.' } else { 'Save an Android APK for manual installation.' }
        Refresh-Selection
        return
    }
    $saveAs.Text=if ($deliveryBox.SelectedIndex -eq 1) { 'SD card...' } else { 'Save as...' }
    $compile.Text=if ($deliveryBox.SelectedIndex -eq 1) { 'Compile + install' } else { 'Compile' }
    $deliveryHint.Text=@(
        'A game ZIP for manual installation. Includes INSTALL.txt and any selected menu images.',
        'Choose your prepared community SD-card root (for example E:\). Files are backed up before replacement.',
        'A ZIP with a click-to-install Windows app. Your friend needs a prepared GSG card; no compiler or WSL.'
    )[$deliveryBox.SelectedIndex]
    Refresh-Selection
})
$deviceBox.Add_TextChanged({ Refresh-Selection })
$refreshDevices.Add_Click({
    try {
        $selected=$deviceBox.Text
        $devices=@(Get-SfdAndroidDevices)
        $deviceBox.Items.Clear()
        foreach ($device in $devices) { $null=$deviceBox.Items.Add($device) }
        if ($selected) { $deviceBox.Text=$selected }
        elseif ($devices.Count -eq 1) { $deviceBox.Text=$devices[0] }
        if (-not $devices.Count) { $status.Text='No connected devices. Enter IP:port from the main Wireless debugging screen. Pair first if this PC is not authorized.' }
        else { Refresh-Selection; $deviceBox.DroppedDown=$devices.Count -gt 1 }
    } catch { $status.Text=$_.Exception.Message }
})
$imageButton.Add_Click({
    try {
        $plan=Get-ConsoleBuildPlan -Source $sourceBox.Text
        $selected=Show-GsgArtwork $form $script:artwork
        $folder=Join-Path $script:ConsoleRoot ('.build/desktop/artwork/' + $plan.BuildKey)
        $null=[IO.Directory]::CreateDirectory($folder)
        $stored=@{}
        foreach ($spec in $script:GsgArtSpecs) {
            if (-not $selected.($spec.Key)) { continue }
            $valid=Test-GsgImage $selected.($spec.Key) $spec.Key
            $copy=Join-Path $folder ($spec.Key + '-' + (Get-GsgHash $valid.Path).Substring(0,16) + $valid.Extension)
            if ($valid.Path -ine $copy) { [IO.File]::Copy($valid.Path,$copy,$true) }
            $stored[$spec.Key]=$copy
        }
        Write-GsgUtf8 (Join-Path $folder 'images.json') ($stored | ConvertTo-Json)
        $script:artwork=$stored; $imageButton.Text="Menu images ($($stored.Count))..."; Refresh-Selection
    } catch { $null=[Windows.Forms.MessageBox]::Show($form,$_.Exception.Message,'Choose menu images','OK','Warning') }
})
$shareCompilerButton.Add_Click({ Start-DesktopBuild -ShareCompiler })
$controlsButton.Add_Click({
    try {
        $settings = Get-SfdControllerSettingsPath $sourceBox.Text (Get-SelectedTarget)
        $selected = Show-SfdControllerMapping $form $script:controllerMapping (Get-SelectedTarget) -Analysis $script:controlAnalysis
        if ($null -eq $selected) { return }
        Save-SfdControllerMapping $settings $selected
        $script:controllerMapping = $selected; $script:controllerError = ''
        $script:controlsSaved=$true
        Update-ControlSummary
        Refresh-Selection
    } catch { $null = [Windows.Forms.MessageBox]::Show($form, $_.Exception.Message, 'Controller mapping', 'OK', 'Warning') }
})
$optionsButton.Add_Click({ $optionsPanel.Visible = -not $optionsPanel.Visible })
$chooseAssets.Add_Click({
    $dialog = New-Object Windows.Forms.FolderBrowserDialog
    $dialog.Description = 'Choose the folder containing your sounds, images and other game files.'
    if ($sourceBox.Text -and (Test-Path -LiteralPath $sourceBox.Text -PathType Leaf)) {
        $dialog.SelectedPath = Split-Path -Parent $sourceBox.Text
    }
    if ($dialog.ShowDialog($form) -eq 'OK') { $script:assetOverride = $dialog.SelectedPath; Refresh-Selection }
    $dialog.Dispose()
})
$autoAssets.Add_Click({ $script:assetOverride = ''; Refresh-Selection })
$distroBox.Add_TextChanged({ if ($sourceBox.Text) { Refresh-Selection } })
$setupButton.Add_Click({
    Start-DesktopBuild -PrepareTools
})
$openOutput.Add_Click({
    if ($script:lastResult) { Start-Process -FilePath explorer.exe -ArgumentList ('"' + $script:lastResult.Output + '"') }
})
$testHelp.Add_Click({
    if ((Get-SelectedTarget) -eq 'go') {
        $message = "Quick test:`n`n1. Choose WAV Raiders above and leave GameStation Go selected.`n2. Choose Install on SD card, then select the card root with SD card...`n3. Optionally choose Menu images. Each slot shows its required size/format.`n4. Click Compile + install and wait for success.`n5. Safely eject the card, insert it in the GSG, restart the community menu and launch WAV Raiders.`n`nThe card needs community firmware first. The app backs up replaced files under SFDQB64 Backups.`nTo share a game, choose Share game installer ZIP. Your friend extracts it and opens Install game.exe.`nSave game ZIP is the manual option; follow INSTALL.txt inside it.`n`nD-pad: move. A: fire. B: shield. Home: exit.`nCheck music, effects and controls, then exit and relaunch.`nLangton's Ants is a second demo (no sound). Simple test is a moving square and an A-button tone.`n`nNew games:`nSnake: press Start twice, move with D-pad; eat fruit and relaunch to check the saved high score.`nNishikihebi: press any button, then tap A to advance and dodge missiles.`nBox Zombies: D-pad moves; trackball aims, A shoots at the crosshair, B shoots above the player. Enemies appear every five seconds.`nDesert Rally: D-pad steers; trackball aims, A shoots at the crosshair, B shoots straight ahead.`nIf an older profile is saved, Configure controls > Use suggested controls, save and recompile.`nHome exits each game. Nishikihebi and Box Zombies have no sound."
    } elseif ((Get-SelectedTarget) -eq 'chromecast') {
        $message = "Quick test:`n`n1. Choose WAV Raiders above.`n2. Select Chromecast with Google TV and Install and run on Chromecast.`n3. Click Refresh devices or enter IP:port from the main Wireless debugging screen. This PC must already be paired.`n4. Click Compile + run on TV. After it launches, test movement, fire, shield, music, effects, exit and relaunch. Choose another demo and repeat.`n`nConfigure controls maps a paired gamepad. The stock remote has fewer buttons, so some games need a gamepad.`nRequires Chromecast with Google TV (HD or 4K); older cast-only Chromecasts cannot install APKs. This does not cast or stream the game from your PC.`n`nSee tools/console/CHROMECAST.md in the compiler folder for wireless ADB pairing/install steps."
    } else {
        $message = "Quick test:`n`n1. Choose WAV Raiders above.`n2. Select iiRcade, choose an APK with Save as, then Compile.`n3. Click Open package folder.`n4. Install the saved APK using your cabinet's APK installation method.`n`nThe APK includes ARM32 and ARM64 libraries, with minimum Android API 23 and target API 28. Configure controls uses SDL gamepad buttons; check all six cabinet action buttons, Start and Back on the real cabinet.`n`nTest movement, fire, shield, sound, exit and relaunch on the cabinet. Chromecast tests exercise the shared Android runtime, but do not verify cabinet controls or firmware. Direct Chromecast installation is separate; iiRcade exports an APK."
    }
    $null = [Windows.Forms.MessageBox]::Show($form, $message, 'Try your game', 'OK', 'Information')
})

$timer = New-Object Windows.Forms.Timer
$timer.Interval = 600
function Update-DesktopBuild {
    if (-not $script:buildProcess) { return }
    $log = $script:logPath
    if (Test-Path -LiteralPath $log) {
        $text = (Get-Content -LiteralPath $log -Tail 180 -ErrorAction SilentlyContinue) -join "`r`n"
        if ($text -ne $details.Text) {
            $details.Text = $text
            $details.SelectionStart = $details.TextLength
            $details.ScrollToCaret()
        }
    }
    if (-not $script:buildProcess.HasExited) {
        $elapsed = [DateTime]::Now - $script:buildStarted
        $progressFile = Join-Path $script:runFolder 'progress.json'
        try {
            $progress = Get-Content -LiteralPath $progressFile -Raw -ErrorAction Stop | ConvertFrom-Json
            if ($null -ne $progress.Percent) {
                $progressBar.Style = 'Continuous'; $progressBar.Value = [Math]::Max(0, [Math]::Min(100, [int]$progress.Percent))
                $caption = "$($progress.Stage): $($progress.Percent)%"
            } else { $progressBar.Style = 'Marquee'; $caption = $progress.Stage }
            $status.Text = ('{0} - {1:mm\:ss} elapsed. {2}' -f $caption, $elapsed, $progress.Detail)
        } catch { } # Retain the last status while the worker atomically updates it.
        return
    }
    $timer.Stop()
    try {
        $result = Get-Content -LiteralPath (Join-Path $script:runFolder 'result.json') -Raw | ConvertFrom-Json
        if ($result.RestartRequired) {
            $status.Text = 'Setup needs a Windows restart. Restart, reopen this app and Compile again.'
            $progressBar.Style = 'Continuous'; $progressBar.Value = 0
            return
        }
        if ($script:buildProcess.ExitCode -ne 0 -or -not $result.Success) {
            throw $result.Error
        }
        $script:lastResult = $result
        $openOutput.Enabled = -not $result.PrepareTools
        $progressBar.Style = 'Continuous'; $progressBar.Value = 100
        if ($result.PrepareTools) { $status.Text = 'Tools ready. Open a program or choose a demo to compile.' }
        elseif ($result.SoundWarnings -gt 0) {
            $status.Text = "Finished with $($result.SoundWarnings) sound file warnings. See details. Output: $($result.Package)"
            $soundWarnings = @(Get-Content -LiteralPath $log | Where-Object { $_ -match 'Sound file (not found|needs a path)' })
            if ($soundWarnings) { $details.AppendText("`r`nSound file warnings`r`n" + ($soundWarnings -join "`r`n")) }
        } elseif ($result.Delivery -eq 'sd') { $status.Text="Installed on $($result.Package). Safely eject the card, then restart the GSG menu. Backup: $($result.Backup)" }
        elseif ($result.Delivery -eq 'device') { $status.Text="Installed and launched on $($result.Model) ($($result.Device))." }
        else { $status.Text = "Ready: $($result.Package)" }
    } catch {
        $status.Text = 'The operation failed. See the details below for the cause and recovery steps.'
        $progressBar.Style = 'Continuous'; $progressBar.Value = 0
        $details.AppendText("`r`n" + $_.Exception.Message + "`r`nFull log: " + $log)
    } finally {
        $script:buildProcess.Dispose()
        $script:buildProcess = $null
        Set-BuildBusy $false
    }
}
$timer.Add_Tick({ Update-DesktopBuild })
function Start-DesktopBuild([switch]$PrepareTools, [switch]$ShareCompiler) {
    if ($script:buildProcess -or $script:analysisBusy) { return }
    try {
        if ($ShareCompiler) {
            $picker=New-Object Windows.Forms.SaveFileDialog; $picker.Title='Share the complete Windows compiler'; $picker.Filter='Windows compiler bundle (*.zip)|*.zip'; $picker.FileName='SuperFlippinDuperQB64-Windows.zip'; $picker.OverwritePrompt=$true
            try { if ($picker.ShowDialog($form) -ne 'OK') { return }; $sharePath=$picker.FileName } finally { $picker.Dispose() }
            $plan=[pscustomobject]@{ Source=''; Target='go'; Destination=$sharePath; Name='' }; $overwrite=$true
        } elseif ($PrepareTools) {
            $plan = [pscustomobject]@{ Source = ''; Target = (Get-SelectedTarget); Destination = ''; Name = '' }
            $overwrite = $false
        } else {
            $plan = Get-SelectedBuildPlan
            $overwrite = Test-Path -LiteralPath $plan.Destination
            if ($plan.Delivery -eq 'sd') {
                $message="Compile and install '$($plan.Name)' on this card?`n`n$($plan.Destination)`n`nThe game, menu registration and selected images will be installed. Changed existing files are backed up under SFDQB64 Backups. Keep the card connected until success."
                if ([Windows.Forms.MessageBox]::Show($form,$message,'Install on SD card?','YesNo','Question') -ne 'Yes') { return }
                $overwrite=$true
            } elseif ($plan.Delivery -eq 'device') {
                $overwrite=$false
            } elseif ($overwrite) {
                $answer = [Windows.Forms.MessageBox]::Show($form, "Replace this file after a successful build?`n`n$($plan.Destination)", 'Replace output file?', 'YesNo', 'Question')
                if ($answer -ne 'Yes') { return }
            }
        }
        $script:runFolder = Join-Path $script:ConsoleRoot ('.build/desktop/runs/' + [DateTime]::Now.ToString('yyyyMMdd-HHmmss') + '-' + [Guid]::NewGuid().ToString('N').Substring(0, 8))
        $null = New-Item -ItemType Directory -Path $script:runFolder -Force
        $script:logPath = Get-ConsoleBuildLogPath -RunFolder $script:runFolder -Source $plan.Source -Target $plan.Target -PrepareTools:$PrepareTools
        $requestFile = Join-Path $script:runFolder 'request.json'
        $gameName = $plan.Name
        @{ Source = $plan.Source; Target = $plan.Target; Name = $gameName; Assets = $script:assetOverride; Distro = $distroBox.Text.Trim(); Jobs=$(if ($jobsBox.SelectedIndex -eq 0) { 'auto' } else { [string]$jobsBox.SelectedItem }); OutputFile = $(if ($plan.Delivery -eq 'device') { '' } else { $plan.Destination }); Device=$plan.Device; Overwrite = [bool]$overwrite; PrepareTools = [bool]$PrepareTools; Delivery=$plan.Delivery; SdCard=$plan.SdCard; Artwork=$script:artwork; Controls=$plan.Controls; Action=$(if ($ShareCompiler) { 'ShareCompiler' } else { 'Build' }) } |
            ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $requestFile -Encoding UTF8
        Copy-Item -LiteralPath $requestFile -Destination (Join-Path $script:ConsoleRoot '.build/desktop/last-build.json') -Force
        $script:lastResult = $null
        $openOutput.Enabled = $false
        $details.Text = 'Starting the compiler...'
        $status.Text = 'Checking build environment...'
        $progressBar.Style = 'Marquee'
        $worker = Join-Path $PSScriptRoot 'desktop-worker.ps1'
        $arguments = '-NoProfile -ExecutionPolicy Bypass -File "' + $worker + '" -Request "' + $requestFile + '"'
        # Update controls before launching a worker, so a UI failure cannot leave
        # an unmonitored build running. Control names must not shadow switches.
        Set-BuildBusy $true
        $script:buildProcess = Start-Process -FilePath "$env:SystemRoot/System32/WindowsPowerShell/v1.0/powershell.exe" -ArgumentList $arguments -WindowStyle Hidden -PassThru
        $null = $script:buildProcess.Handle
        $script:buildStarted = [DateTime]::Now
        $timer.Start()
    } catch {
        $status.Text = $_.Exception.Message
        if ($script:buildProcess) { $timer.Start() }
        else { Set-BuildBusy $false }
    }
}
$compile.Add_Click({ Start-DesktopBuild })
foreach ($entry in @(
    @($browse,'Choose the main .bas program. If it uses files, select their folder under Game files.'),
    @($sourceBox,'Your BASIC program stays on the PC. Only compiled game files go to the SD card.'),
    @($raiders,'Loads a complete example with automatically generated sound and graphics.'),
    @($ants,'Loads a graphics demo with its license included. This demo has no sound.'),
    @($smoke,'Loads a small graphics, controls and tone test for a first build.'),
    @($defender,'Galactic Defender: D-pad moves; Space starts/fires; Home exits. Single player.'),
    @($mines,'Lineup Minesweeper: Start three times accepts defaults. D-pad moves, Space opens, Ctrl flags, X chords. Home exits.'),
    @($rally,'Desert Rally trackball demo: D-pad steers; trackball aims; A fires at the crosshair; B fires ahead. No score or collisions. Home exits.'),
    @($snake,'Snake by SkyQuest. Start twice: easy mode, then no on-screen keypad. D-pad moves; Home exits. Saves high scores.'),
    @($nishikihebi,'Nishikihebi by m-ushi. Press any button to start, then tap A to advance and dodge missiles. Home exits. No sound.'),
    @($zombies,'Box Zombies trackball demo by vivid-pixel. D-pad moves; trackball aims; A fires at the crosshair; B fires above the player. Home exits. No sound.'),
    @($targetBox,'GSG creates a GameStation Go ZIP. iiRcade and Chromecast with Google TV create Android APKs. Older cast-only Chromecasts are not supported.'),
    @($nameBox,'GSG: menu entry and executable name. Android: launcher display name. Keep the GSG name for updates; give different games distinct names.'),
    @($optionsButton,'Advanced tool setup. Most users can leave the WSL distribution blank.'),
    @($controlsButton,'Choose the keyboard keys your game already uses. Saved per source and target, then included in the compiled game.'),
    @($distroBox,'Blank installs the managed Debian 12 environment. Enter an existing WSL distro only if you configured one.'),
    @($setupButton,'Downloads and prepares build tools without compiling a game. First setup may need a Windows restart.'),
    @($chooseAssets,'Select the folder containing files your game loads. Paths inside it must match paths in BASIC.'),
    @($autoAssets,'Use the assets folder next to the BASIC file, or automatic demo assets.'),
    @($deliveryBox,'GSG: ZIP, SD installation or installer bundle. Chromecast: save an APK or install and run directly on the TV.'),
    @($deviceBox,'Choose a paired ADB serial or enter IP:port from the main Wireless debugging screen. The connection port can change after a reboot.'),
    @($refreshDevices,'Lists devices currently connected to this PC through Android Platform Tools. You can also enter the Chromecast connection address directly.'),
    @($imageButton,'Optional box cover, screenshot, marquee, SFDQB64 carousel, logo and background. Exact sizes and previews are shown inside.'),
    @($saveAs,'Choose a ZIP or APK filename, or the SD-card root for direct GSG installation.'),
    @($compile,'Builds on the PC, then saves or installs only after successful compilation. Keep the selected SD card connected.'),
    @($shareCompilerButton,'Creates the complete Windows compiler ZIP with source, licenses and bundled GSG tools. Your games, logs and personal build cache are excluded.'),
    @($openOutput,'Opens the saved package folder, or the selected SD card after installation.'),
    @($testHelp,'Shows installation and testing steps for the selected target.'),
    @($details,'Progress and detailed errors. The complete dated log is kept in the compiler build cache.')
)) { Set-SfdTip $entry[0] $entry[1] }
$form.Add_FormClosing({
    param($sender, $eventArgs)
    if ($script:buildProcess -and -not $script:buildProcess.HasExited) {
        $eventArgs.Cancel = $true
        $null = [Windows.Forms.MessageBox]::Show($form, 'Compilation is still running. Please wait for it to finish before closing.', 'Build in progress')
    }
    if(-not $eventArgs.Cancel) { Stop-ControlAnalysis }
})
function Restore-StartupSelection($Previous) {
    # Each launch starts on GSG, even after an Android build. Retain useful
    # source/tool settings without carrying APK destinations into a GSG build.
    $targetBox.SelectedIndex=0
    $distroBox.Text=[string]$Previous.Distro
    if ($Previous.Jobs -and $jobsBox.Items.Contains([string]$Previous.Jobs)) { $jobsBox.SelectedItem=[string]$Previous.Jobs } else { $jobsBox.SelectedIndex=0 }
    $deviceBox.Text=[string]$Previous.Device
    if ($Previous.Source) {
        Select-Source $Previous.Source
        if ($Previous.Target -eq 'go' -and $Previous.Name) { $nameBox.Text=[string]$Previous.Name }
        $script:assetOverride=[string]$Previous.Assets
        if ($Previous.Target -eq 'go' -and $Previous.Delivery -in @($null,'','package')) {
            $destinationBox.Text=[string]$Previous.OutputFile
        }
        Refresh-Selection
    }
}
$form.Add_Shown({
    if($ValidateUi) { return }
    if ($Source) { Select-Source $Source; return }
    $saved = Join-Path $script:ConsoleRoot '.build/desktop/last-build.json'
    if (Test-Path -LiteralPath $saved) {
        try {
            $previous = Get-Content -LiteralPath $saved -Raw | ConvertFrom-Json
            Restore-StartupSelection $previous
        } catch { $status.Text = 'Choose a source and output to start a new build.' }
    }
})
try {
    if ($ValidateUi) {
        Show-SfdControllerMapping $form $null go -ValidateUi
        Show-SfdControllerMapping $form $null iircade -ValidateUi
        Show-SfdControllerMapping $form $null chromecast -ValidateUi
        if ($form.Visible -or $compile.Enabled -or $openOutput.Enabled) { throw 'Initial window state is incorrect.' }
        Restore-StartupSelection ([pscustomobject]@{ Target='chromecast'; Delivery='device'; Source=(Join-Path $script:ConsoleRoot 'tools/console/demos/wav-raiders/wav-raiders.bas'); Name='TV: incompatible/name'; OutputFile='C:\previous-game.apk' })
        if ((Get-SelectedTarget) -ne 'go' -or $deliveryBox.SelectedIndex -ne 0 -or $destinationBox.Text -or $nameBox.Text -ne 'wav-raiders') { throw 'Startup must default to GSG without restoring Android-only names or destinations.' }
        if(-not $script:controlAnalysis -or $script:analysisBusy -or $analysisTimer.Enabled) { throw 'Opening a BASIC file must complete background control analysis.' }
        # Exercise file selection, the hidden worker, on-disk report and actual
        # RichTextBox character colors together, without displaying a window.
        $auditFixture=Join-Path $script:ConsoleRoot ('.build/audit-ui-'+[Guid]::NewGuid().ToString('N').Substring(0,8))
        $null=[IO.Directory]::CreateDirectory($auditFixture)
        [IO.File]::WriteAllText((Join-Path $auditFixture 'native.bi'),"DECLARE LIBRARY`r`nEND DECLARE")
        [IO.File]::WriteAllText((Join-Path $auditFixture 'game.bas'),"'`$INCLUDE:'native.bi'`r`nIF _KEYDOWN(32) THEN PRINT 1`r`nimage& = _LOADIMAGE(`"missing.png`")")
        Select-Source (Join-Path $auditFixture 'game.bas')
        $warningStart=$details.Text.IndexOf('WARNING [NATIVE-LIBRARY]')
        if($warningStart -lt 0 -or $details.Text -notmatch 'native.bi:1' -or $status.Text -notmatch 'compatibility warnings') { throw 'Opening BASIC did not display compatibility evidence.' }
        $details.Select($warningStart,7)
        if($details.SelectionColor.ToArgb() -ne [Drawing.Color]::FromArgb(255,85,85).ToArgb()) { throw 'Compatibility warnings must be RED in the log.' }
        $details.Select(0,7)
        if($details.SelectionColor.ToArgb() -ne [Drawing.Color]::White.ToArgb()) { throw 'Normal log text must remain white.' }
        if((Get-Content -LiteralPath (Join-Path $script:analysisFolder 'analysis.log') -Raw) -notmatch 'WARNING \[NATIVE-LIBRARY\]') { throw 'Selection audit log was not saved.' }
        $destinationBox.Text=Join-Path $auditFixture 'game.zip'; Refresh-Selection
        if (-not $compile.Enabled) { throw 'File and compatibility diagnostics must leave compilation enabled.' }
        Show-SfdDependencies $form (Get-SelectedBuildPlan) -ValidateUi
        if (-not $compile.Enabled) { throw 'Opening dependency diagnostics changed build readiness.' }
        # Tailed build output uses the same warning coloring even with timestamps.
        $details.Text='[2026-12-05T12:00:00 +1.000s] WARNING [NATIVE-LIBRARY] test'
        $details.Select($details.Text.IndexOf('WARNING'),7)
        if($details.SelectionColor.ToArgb() -ne [Drawing.Color]::FromArgb(255,85,85).ToArgb()) { throw 'Timestamped log warnings lost their red color.' }
        Select-Source (Join-Path $script:ConsoleRoot 'tools/console/demos/wav-raiders/wav-raiders.bas')
        if($details.Text -match 'WARNING \[NATIVE-LIBRARY\]') { throw 'Changing source left stale compatibility warnings.' }
        # Exercise the actual asynchronous worker without the validation helper waiting.
        Start-ControlAnalysis
        if(-not $script:analysisBusy -or $compile.Enabled -or $browse.Enabled -or $targetBox.Enabled -or $setupButton.Enabled -or $shareCompilerButton.Enabled -or $saveAs.Enabled -or $controlsPanel.Enabled -or $testHelp.Enabled -or $progressBar.Style -ne 'Marquee') { throw 'Analysis must lock every setup action and display progress.' }
        if($env:SFD_QB64_ANALYSIS_BUSY_CAPTURE) {
            $form.ShowInTaskbar=$false; $form.Opacity=0; $form.Show(); $form.PerformLayout()
            $capture=[Drawing.Bitmap]::new($form.Width,$form.Height)
            try { $form.DrawToBitmap($capture,[Drawing.Rectangle]::new(0,0,$form.Width,$form.Height)); $capture.Save($env:SFD_QB64_ANALYSIS_BUSY_CAPTURE,[Drawing.Imaging.ImageFormat]::Png) }
            finally { $capture.Dispose(); $form.Hide() }
        }
        Refresh-Selection
        Start-DesktopBuild
        if($script:buildProcess -or $status.Text -notmatch 'Analyzing BASIC controls') { throw 'Refresh/build cannot bypass analysis busy state.' }
        Wait-ControlAnalysisForTest
        if(-not $browse.Enabled -or $script:analysisProcess) { throw 'Analysis completion did not restore the window or dispose the worker.' }
        # Use an isolated profile root so these tests never change real saved controls.
        $profileRoot=$script:ConsoleRoot
        try {
            # Leave room for atomic-save suffixes under Windows PowerShell's
            # MAX_PATH limit when self-testing an extracted release.
            $script:ConsoleRoot=Join-Path $profileRoot ('.build/ui-'+[Guid]::NewGuid().ToString('N').Substring(0,8))
            $profile=Get-SfdControllerSettingsPath $sourceBox.Text go
            Save-SfdControllerMapping $profile @{A='upper_q'; LightA='off'}
            Start-ControlAnalysis; Wait-ControlAnalysisForTest
            if($script:controllerMapping.A -cne 'upper_q' -or $script:controllerMapping.LightA -ne 'off' -or -not $script:controlsSaved) { throw 'Analysis overwrote saved controls or lighting.' }
            Show-SfdControllerMapping $form $script:controllerMapping go -Analysis $script:controlAnalysis -ValidateUi
            # A real sleeping worker tests timeout and cleanup without waiting 45 seconds.
            Start-ControlAnalysis
            $script:analysisStarted=[DateTime]::UtcNow.AddSeconds(-50)
            Update-ControlAnalysis
            if($script:analysisBusy -or $script:analysisProcess -or $script:analysisFailure -notmatch '45 seconds' -or -not $browse.Enabled -or $script:controllerMapping.A -cne 'upper_q') { throw 'Analysis timeout did not recover and preserve controls.' }
            Start-ControlAnalysis; Stop-ControlAnalysis; Set-BuildBusy $false
            if($script:analysisProcess -or $analysisTimer.Enabled) { throw 'Closing/cancelling analysis left a worker behind.' }
        } finally { Stop-ControlAnalysis; $script:ConsoleRoot=$profileRoot }
        Start-ControlAnalysis; Wait-ControlAnalysisForTest
        if ($compile.Enabled -or $assetsBox.Text -ne '(generated automatically)') { throw 'Selecting a demo must still require an output filename.' }
        $destinationBox.Text = Join-Path ([IO.Path]::GetTempPath()) ('qb64-test-' + [Guid]::NewGuid().ToString('N') + '.zip')
        Refresh-Selection
        if (-not $compile.Enabled) { throw 'Valid source and output must enable compilation.' }
        # Exercise the same dynamic caller scope as Start-DesktopBuild. The old
        # Share compiler control collided with its ShareCompiler switch here.
        foreach ($sharing in @($false, $true)) {
            & {
                param([switch]$ShareCompiler)
                Set-BuildBusy $true
                if ($compile.Enabled -or $shareCompilerButton.Enabled -or $setupButton.Enabled -or $saveAs.Enabled) { throw 'Build startup must disable all build actions.' }
                Set-BuildBusy $false
                if (-not $compile.Enabled -or -not $shareCompilerButton.Enabled -or -not $setupButton.Enabled -or -not $saveAs.Enabled) { throw 'Build completion must restore build actions.' }
            } -ShareCompiler:$sharing
        }
        # Run the real start/progress/completion handlers without opening a
        # window or compiling. End-to-end release checks exercise the worker.
        & {
            $originalRoot = $script:ConsoleRoot
            # Keep test logs within Windows PowerShell's legacy path limit,
            # including when the release itself is extracted in a deep folder.
            $script:ConsoleRoot = Join-Path $originalRoot ('.build/ui/' + [Guid]::NewGuid().ToString('N').Substring(0,8))
            $script:uiWorkerLaunches = 0
            $script:uiLaunchFails = $false
            function Start-Process {
                param($FilePath, $ArgumentList, $WindowStyle, [switch]$PassThru)
                $script:uiWorkerLaunches++
                if ($script:uiLaunchFails) { throw 'Simulated worker launch failure.' }
                if ($WindowStyle -ne 'Hidden' -or -not $PassThru -or $ArgumentList -notmatch 'desktop-worker.ps1') { throw 'Incorrect worker launch arguments.' }
                $script:uiWorker = [pscustomobject]@{ Handle=1; HasExited=$false; ExitCode=0; Disposed=$false }
                $script:uiWorker | Add-Member ScriptMethod Dispose { $this.Disposed=$true }
                return $script:uiWorker
            }
            try {
                Start-DesktopBuild
                if ($script:uiWorkerLaunches -ne 1 -or -not $timer.Enabled -or $compile.Enabled -or $shareCompilerButton.Enabled) { throw 'Build startup did not enter the monitored busy state.' }
                Start-DesktopBuild
                if ($script:uiWorkerLaunches -ne 1) { throw 'A second click launched another worker.' }
                Write-GsgUtf8 $script:logPath 'Lifecycle test compiler output'
                Write-GsgUtf8 (Join-Path $script:runFolder 'progress.json') '{"Stage":"Compiling test","Percent":40,"Detail":"Building game"}'
                Update-DesktopBuild
                if ($progressBar.Value -ne 40 -or $status.Text -notmatch 'Compiling test: 40%' -or $details.Text -notmatch 'Lifecycle test compiler output') { throw 'Running build progress did not reach the window.' }
                Write-GsgUtf8 (Join-Path $script:runFolder 'result.json') (@{ Success=$true; Delivery='package'; Package=$destinationBox.Text; Output=(Split-Path -Parent $destinationBox.Text); SoundWarnings=0; PrepareTools=$false; RestartRequired=$false } | ConvertTo-Json)
                $script:uiWorker.HasExited=$true
                Update-DesktopBuild
                if ($script:buildProcess -or $timer.Enabled -or -not $script:uiWorker.Disposed -or -not $compile.Enabled -or -not $openOutput.Enabled -or $progressBar.Value -ne 100 -or $status.Text -notmatch '^Ready:') { throw 'Successful completion did not restore the window.' }
                Start-DesktopBuild
                Write-GsgUtf8 (Join-Path $script:runFolder 'result.json') '{"Success":false,"Error":"Simulated compiler failure.","RestartRequired":false}'
                $script:uiWorker.HasExited=$true; $script:uiWorker.ExitCode=1
                Update-DesktopBuild
                if ($script:buildProcess -or $timer.Enabled -or -not $compile.Enabled -or $openOutput.Enabled -or $details.Text -notmatch 'Simulated compiler failure') { throw 'Failed compilation did not restore the window with its error.' }
                $script:uiLaunchFails=$true
                Start-DesktopBuild
                if ($script:buildProcess -or $timer.Enabled -or -not $compile.Enabled -or $status.Text -ne 'Simulated worker launch failure.') { throw 'Worker launch failure left the window busy.' }
            } finally {
                $timer.Stop(); $script:buildProcess=$null; $script:ConsoleRoot=$originalRoot
                $script:lastResult=$null; $openOutput.Enabled=$false
            }
        }
        foreach ($c in @($browse,$targetBox,$nameBox,$deliveryBox,$imageButton,$saveAs,$compile,$shareCompilerButton,$chooseAssets)) {
            if (-not $script:tips.GetToolTip($c)) { throw "Missing help tooltip: $($c.Text)" }
        }
        $deliveryBox.SelectedIndex=1
        if ($compile.Enabled -or $destinationBox.Text -or $saveAs.Text -ne 'SD card...') { throw 'Direct install must require an SD card.' }
        $deliveryBox.SelectedIndex=2
        $destinationBox.Text=Join-Path ([IO.Path]::GetTempPath()) 'share-game.zip'; Refresh-Selection
        if ((Get-SelectedBuildPlan).Delivery -ne 'bundle' -or -not $compile.Enabled) { throw 'Share game installer mode is not connected.' }
        $deliveryBox.SelectedIndex=0
        $destinationBox.Text=Join-Path ([IO.Path]::GetTempPath()) 'game.zip'; Refresh-Selection
        if ($env:SFD_QB64_UI_CAPTURE) {
            $form.ShowInTaskbar=$false; $form.Opacity=0; $form.Show(); $form.PerformLayout()
            $capture=[Drawing.Bitmap]::new($form.Width,$form.Height)
            try { $form.DrawToBitmap($capture,[Drawing.Rectangle]::new(0,0,$form.Width,$form.Height)); $capture.Save($env:SFD_QB64_UI_CAPTURE,[Drawing.Imaging.ImageFormat]::Png) }
            finally { $capture.Dispose(); $form.Hide() }
        }
        $null=Show-GsgArtwork $form @{} -ValidateUi
        if ($nameBox.Text -cne 'wav-raiders') { throw 'Game name must default to the BASIC filename.' }
        $nameBox.Text = 'Morph Falls'
        if ((Get-SelectedBuildPlan).Name -cne 'Morph Falls') { throw 'The build must use the entered game name.' }
        $nameBox.Text = 'Morph/Falls:Deluxe'
        if ($nameBox.Text -cne 'Morph Falls' -or $status.Text -ne $script:GoNameForbiddenMessage) {
            throw 'Pasting forbidden filename characters must preserve the previous name.'
        }
        foreach ($invalidName in @('', 'CON.txt', 'Game.', 'go-display', 'LAST-RUN.LOG', ('a' * 256))) {
            $nameBox.Text = $invalidName
            if ($compile.Enabled) { throw "Compilation accepted an invalid game name: '$invalidName'." }
        }
        $nameBox.Text = "Langton's Ants"
        if (-not $compile.Enabled) { throw 'A valid game name must re-enable compilation.' }
        $targetBox.SelectedIndex = 1
        if ((Get-SelectedTarget) -ne 'iircade' -or $openOutput.Enabled -or $compile.Enabled -or $destinationBox.Text) { throw 'Target switching must require a new output filename.' }
        $nameBox.Text = 'TV: Game & Demo'
        $destinationBox.Text = Join-Path $script:ConsoleRoot '.build/ui-check.apk'
        Refresh-Selection
        if ((Get-SelectedBuildPlan).Name -cne 'TV: Game & Demo') { throw 'Android launcher names must reach the build plan without GSG filename restrictions.' }
        $targetBox.SelectedIndex = 2
        if ((Get-SelectedTarget) -ne 'chromecast' -or $compile.Enabled -or $destinationBox.Text -or $deliveryBox.Items.Count -ne 2) { throw 'Chromecast must offer APK export and device installation and reset the destination.' }
        if ($script:controlAnalysis.Target -ne 'chromecast') { throw 'Chromecast must receive its own control analysis.' }
        $destinationBox.Text = Join-Path $script:ConsoleRoot '.build/ui-chromecast.apk'
        Refresh-Selection
        if ((Get-SelectedBuildPlan).Target -ne 'chromecast' -or -not $compile.Enabled) { throw 'Chromecast must become buildable after choosing an APK.' }
        $deliveryBox.SelectedIndex=1
        if ($compile.Enabled) { throw 'Direct installation must require a selected device.' }
        $deviceBox.Text='192.0.2.1:45678'
        $directPlan=Get-SelectedBuildPlan
        if (-not $compile.Enabled -or $directPlan.Delivery -ne 'device' -or $directPlan.Device -ne $deviceBox.Text -or $directPlan.Destination -ne $directPlan.Package) { throw 'Chromecast direct installation must not require an output picker.' }
        & {
            $originalRoot=$script:ConsoleRoot
            $script:ConsoleRoot=Join-Path $originalRoot ('.build/ui-'+[Guid]::NewGuid().ToString('N').Substring(0,8))
            function Start-Process {
                param($FilePath,$ArgumentList,$WindowStyle,[switch]$PassThru)
                if ($WindowStyle -ne 'Hidden' -or $ArgumentList -notmatch 'desktop-worker.ps1') { throw 'Direct deployment must use the shared hidden worker.' }
                [pscustomobject]@{ Handle=1; HasExited=$false; ExitCode=0 }
            }
            try {
                Start-DesktopBuild
                $request=Get-Content -LiteralPath (Join-Path $script:runFolder 'request.json') -Raw | ConvertFrom-Json
                if ($request.Target -ne 'chromecast' -or $request.Delivery -ne 'device' -or $request.Device -ne '192.0.2.1:45678' -or $request.OutputFile -or $request.Name -ne 'TV: Game & Demo') { throw 'GUI direct-deployment request lost its selected device, name or delivery mode.' }
            } finally { $timer.Stop(); $script:buildProcess=$null; $script:ConsoleRoot=$originalRoot; Set-BuildBusy $false }
        }
        $deviceBox.Text='bad device'
        if ($compile.Enabled) { throw 'Invalid device addresses must disable compilation.' }
        $deviceBox.Text='192.0.2.1:45678'
        $targetBox.SelectedIndex=1
        if ($deliveryBox.Items.Count -ne 1 -or $deliveryBox.SelectedIndex -ne 0 -or $compile.Text -ne 'Compile' -or $compile.Enabled -or $destinationBox.Text) { throw 'Switching from Chromecast direct install to iiRcade must restore APK-only export.' }
        $destinationBox.Text=Join-Path $script:ConsoleRoot '.build/ui-iircade-audit.apk'
        Refresh-Selection
        $arcadePlan=Get-SelectedBuildPlan
        if ($arcadePlan.Target -ne 'iircade' -or $arcadePlan.Delivery -ne 'package' -or $arcadePlan.Device -or $script:controlAnalysis.Target -ne 'iircade') { throw 'iiRcade inherited Chromecast deployment or analysis settings.' }
        & {
            $originalRoot=$script:ConsoleRoot
            $script:ConsoleRoot=Join-Path $originalRoot ('.build/ui-'+[Guid]::NewGuid().ToString('N').Substring(0,8))
            function Start-Process {
                param($FilePath,$ArgumentList,$WindowStyle,[switch]$PassThru)
                if ($WindowStyle -ne 'Hidden' -or $ArgumentList -notmatch 'desktop-worker.ps1') { throw 'iiRcade must use the shared hidden worker.' }
                [pscustomobject]@{ Handle=1; HasExited=$false; ExitCode=0 }
            }
            try {
                foreach ($toolsOnly in @($false,$true)) {
                    Start-DesktopBuild -PrepareTools:$toolsOnly
                    $request=Get-Content -LiteralPath (Join-Path $script:runFolder 'request.json') -Raw | ConvertFrom-Json
                    if ($request.Target -ne 'iircade' -or [bool]$request.PrepareTools -ne $toolsOnly -or $request.Device) { throw 'iiRcade build/tool preparation lost its target or inherited a TV device.' }
                    if (-not $toolsOnly -and ($request.Delivery -ne 'package' -or $request.OutputFile -notlike '*.apk' -or $request.Name -ne 'TV: Game & Demo' -or -not $request.Controls)) { throw 'iiRcade worker request lost APK output, game name or controls.' }
                    $timer.Stop(); $script:buildProcess=$null; Set-BuildBusy $false
                }
            } finally { $timer.Stop(); $script:buildProcess=$null; $script:ConsoleRoot=$originalRoot; Set-BuildBusy $false }
        }
        $targetBox.SelectedIndex=2
        $deliveryBox.SelectedIndex=0
        if ($compile.Enabled -or $destinationBox.Text) { throw 'Switching back to APK export must require a destination.' }
        Select-Source (Join-Path $script:ConsoleRoot 'tools/console/demos/langtons-ants/ants-console.bas')
        if ($compile.Enabled -or -not (Test-Path -LiteralPath (Join-Path $assetsBox.Text 'LICENSE'))) { throw 'Ants assets were not selected.' }
        foreach ($slug in @('snake', 'nishikihebi', 'box-zombies', 'galactic-defender', 'lineup-minesweeper', 'desert-rally')) {
            Select-Source (Join-Path $script:ConsoleRoot "tools/console/demos/$slug/$slug.bas")
            if ($compile.Enabled -or -not (Test-Path -LiteralPath (Join-Path $assetsBox.Text 'LICENSE'))) { throw "$slug assets were not selected." }
            $destinationBox.Text = Join-Path $script:ConsoleRoot ".build/$slug-ui-check.apk"
            Refresh-Selection
            if (-not $compile.Enabled) { throw "$slug must be ready to compile after choosing a destination." }
        }
        Select-Source (Join-Path $script:ConsoleRoot 'does-not-exist.bas')
        if ($compile.Enabled) { throw 'Invalid source must disable compilation.' }
        if ($form.Visible) { throw 'The UI check must not display a window.' }
        Write-Output 'UI checks passed without displaying a window: automatic analysis, red compatibility warnings, advisory compilation, saved audit logs, stale-warning removal, busy lock, saved controls, timeout/retry/worker cleanup, initialization, demos, game name validation, assets, target selection, build lifecycle, invalid source and clean shutdown.'
    } else { $null = $form.ShowDialog() }
}
finally { Stop-ControlAnalysis; $analysisTimer.Dispose(); $timer.Dispose(); $script:tips.Dispose(); $form.Dispose() }
