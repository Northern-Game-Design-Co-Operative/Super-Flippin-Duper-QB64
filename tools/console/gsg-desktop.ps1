# UI helpers. All image acceptance and card checks also run in the worker.
function Set-SfdTip($Control, [string]$Text) {
    $script:tips.SetToolTip($Control,$Text)
    $Control.AccessibleDescription = $Text
}
function Show-GsgArtwork($Owner, $Selection, [switch]$ValidateUi) {
    $dialog = New-Object Windows.Forms.Form
    $dialog.Text = 'GSG menu images (optional)'; $dialog.Size = New-Object Drawing.Size(860,760)
    $dialog.MinimumSize = $dialog.Size; $dialog.StartPosition = 'CenterParent'; $dialog.Font = $Owner.Font
    $panel = New-Object Windows.Forms.FlowLayoutPanel
    $panel.Dock='Fill'; $panel.AutoScroll=$true; $panel.FlowDirection='TopDown'; $panel.WrapContents=$false; $panel.Padding=New-Object Windows.Forms.Padding(16)
    $dialog.Controls.Add($panel)
    $intro = New-Object Windows.Forms.Label; $intro.AutoSize=$true; $intro.MaximumSize=New-Object Drawing.Size(790,0)
    $intro.Text="Click a preview or Replace to choose an image. Sizes below are width x height.`nRGB/RGBA color only; 16 MB maximum. Images are never resized automatically.`nSystem artwork is for the GSG theme. A screenshot takes priority over a box cover in that theme."
    $panel.Controls.Add($intro)
    $chosen = @{}; foreach ($spec in $script:GsgArtSpecs) { if ($Selection.($spec.Key)) { $chosen[$spec.Key] = $Selection.($spec.Key) } }
    $pictures = @()
    foreach ($spec in $script:GsgArtSpecs) {
        $row = New-Object Windows.Forms.FlowLayoutPanel; $row.Size=New-Object Drawing.Size(790,87)
        $picture = New-Object Windows.Forms.PictureBox; $picture.Size=New-Object Drawing.Size(112,76); $picture.SizeMode='Zoom'; $picture.BorderStyle='FixedSingle'; $picture.Cursor=[Windows.Forms.Cursors]::Hand
        $label = New-Object Windows.Forms.Label; $label.Size=New-Object Drawing.Size(390,78)
        $replace = New-Object Windows.Forms.Button; $replace.Text='Replace...'; $replace.Size=New-Object Drawing.Size(112,34)
        $clear = New-Object Windows.Forms.Button; $clear.Text='Clear'; $clear.Size=New-Object Drawing.Size(80,34)
        $state = [pscustomobject]@{ Spec=$spec; Picture=$picture; Label=$label; Selection=$chosen; Owner=$dialog }
        $refresh = {
            param($state)
            if ($state.Picture.Image) { $state.Picture.Image.Dispose(); $state.Picture.Image=$null }
            $path = $state.Selection[$state.Spec.Key]
            $caption = if ($path) { [IO.Path]::GetFileName($path) } else { 'No replacement selected; existing card image is kept.' }
            $state.Label.Text = "$($state.Spec.Label)`n$($state.Spec.Width) x $($state.Spec.Height) pixels | $($state.Spec.Format)`n$caption"
            if ($path) {
                try { $null=Test-GsgImage $path $state.Spec.Key; $img=[Drawing.Image]::FromFile($path); try { $state.Picture.Image=[Drawing.Bitmap]::new($img) } finally { $img.Dispose() } }
                catch { $state.Label.Text += "`nFile needs replacing: $($_.Exception.Message)" }
            }
        }
        $state | Add-Member NoteProperty Refresh $refresh
        & $refresh $state
        $replace.Tag=$state; $clear.Tag=$state; $picture.Tag=$state
        $choose = {
            param($sender,$eventArgs)
            $state=$sender.Tag; $picker=New-Object Windows.Forms.OpenFileDialog
            $picker.Title="Choose $($state.Spec.Label): $($state.Spec.Width) x $($state.Spec.Height)"
            $picker.Filter=if ($state.Spec.Key -eq 'Cover') { 'PNG or JPEG images|*.png;*.jpg;*.jpeg|All files|*.*' } else { 'PNG images|*.png|All files|*.*' }
            try {
                if ($picker.ShowDialog($state.Owner) -ne 'OK') { return }
                $valid=Test-GsgImage $picker.FileName $state.Spec.Key
                $state.Selection[$state.Spec.Key]=$valid.Path
                & $state.Refresh $state
            } catch { $null=[Windows.Forms.MessageBox]::Show($state.Owner,$_.Exception.Message,'Image cannot be used','OK','Warning') }
            finally { $picker.Dispose() }
        }
        $replace.Add_Click($choose); $picture.Add_Click($choose)
        $clear.Add_Click({ param($sender,$e) $s=$sender.Tag; $s.Selection.Remove($s.Spec.Key); & $s.Refresh $s })
        Set-SfdTip $picture 'Click to select a replacement. The original is kept if validation fails.'
        Set-SfdTip $replace "Choose exactly $($spec.Width) x $($spec.Height) pixels in $($spec.Format). Transparency is allowed in PNG."
        Set-SfdTip $clear 'Stop including a replacement for this slot. This does not delete an image already on your SD card.'
        foreach ($c in @($picture,$label,$replace,$clear)) { $row.Controls.Add($c) }
        $panel.Controls.Add($row); $pictures += $picture
    }
    $buttons=New-Object Windows.Forms.FlowLayoutPanel; $buttons.Size=New-Object Drawing.Size(790,45)
    $ok=New-Object Windows.Forms.Button; $ok.Text='Use these images'; $ok.Width=170; $ok.Height=34; $ok.DialogResult='OK'
    $cancel=New-Object Windows.Forms.Button; $cancel.Text='Cancel'; $cancel.Width=110; $cancel.Height=34; $cancel.DialogResult='Cancel'
    $buttons.Controls.Add($ok); $buttons.Controls.Add($cancel); $panel.Controls.Add($buttons); $dialog.AcceptButton=$ok; $dialog.CancelButton=$cancel
    if (Get-Command Set-SfdQBasicTheme -ErrorAction SilentlyContinue) { Set-SfdQBasicTheme $dialog }
    try {
        if ($ValidateUi) {
            if ($pictures.Count -ne 6) { throw 'Six image previews are required.' }
            if ($env:SFD_QB64_ARTWORK_CAPTURE) {
                $dialog.ShowInTaskbar=$false; $dialog.Opacity=0; $dialog.Show(); $dialog.PerformLayout()
                $capture=[Drawing.Bitmap]::new($dialog.Width,$dialog.Height)
                try { $dialog.DrawToBitmap($capture,[Drawing.Rectangle]::new(0,0,$dialog.Width,$dialog.Height)); $capture.Save($env:SFD_QB64_ARTWORK_CAPTURE,[Drawing.Imaging.ImageFormat]::Png) }
                finally { $capture.Dispose(); $dialog.Hide() }
            }
            return ,$Selection
        }
        if ($dialog.ShowDialog($Owner) -eq 'OK') { return ,$chosen }; return ,$Selection
    }
    finally { foreach ($p in $pictures) { if ($p.Image) { $p.Image.Dispose() } }; $dialog.Dispose() }
}
function Show-GsgInstallDialog([string]$BundleRoot, [switch]$ValidateUi) {
    Add-Type -AssemblyName System.Windows.Forms
    [Windows.Forms.Application]::EnableVisualStyles()
    $metadata = Get-Content -LiteralPath (Join-Path $BundleRoot 'gsg-bundle.json') -Raw | ConvertFrom-Json
    if ($metadata.Version -ne 1 -or $metadata.Package -ne 'game.zip') { throw 'Unsupported game bundle. Ask its author for a new installer ZIP.' }
    $package = Get-GsgSafePath $BundleRoot $metadata.Package
    if ((Get-GsgHash $package) -ne $metadata.SHA256) { throw 'game.zip is damaged or was changed. Extract the original bundle again.' }
    $art = @{}
    foreach ($spec in $script:GsgArtSpecs) {
        if ($metadata.Artwork.($spec.Key)) {
            $path=Get-GsgSafePath $BundleRoot $metadata.Artwork.($spec.Key)
            $null=Test-GsgImage $path $spec.Key; $art[$spec.Key]=$path
        }
    }
    $window=New-Object Windows.Forms.Form; $window.Text='Install a GSG game'; $window.Size=New-Object Drawing.Size(720,420); $window.StartPosition='CenterScreen'; $window.Font=New-Object Drawing.Font('Segoe UI',10)
    $panel=New-Object Windows.Forms.FlowLayoutPanel; $panel.Dock='Fill'; $panel.FlowDirection='TopDown'; $panel.WrapContents=$false; $panel.Padding=New-Object Windows.Forms.Padding(20); $window.Controls.Add($panel)
    $help=New-Object Windows.Forms.Label; $help.Size=New-Object Drawing.Size(650,76); $help.Text="Insert a prepared GSG community SD card into your PC, then choose its root (for example E:\).`nThe installer adds the game, menu support and any supplied images. Existing files are backed up on the card. No compiler or Internet is needed."
    $pathBox=New-Object Windows.Forms.TextBox; $pathBox.Width=650; $pathBox.ReadOnly=$true
    $choose=New-Object Windows.Forms.Button; $choose.Text='Choose SD card...'; $choose.Size=New-Object Drawing.Size(200,36)
    $info=New-Object Windows.Forms.Label; $info.Size=New-Object Drawing.Size(650,90); $info.Text='Choose the folder containing Games and bin. Blank cards must be prepared first.'
    $install=New-Object Windows.Forms.Button; $install.Text='Install'; $install.Size=New-Object Drawing.Size(200,36); $install.Enabled=$false
    foreach ($c in @($help,$pathBox,$choose,$info,$install)) { $panel.Controls.Add($c) }
    $script:tips=New-Object Windows.Forms.ToolTip; $script:tips.AutoPopDelay=20000
    Set-SfdTip $choose 'Select the SD-card drive itself, not its Games folder. Your existing games and firmware are preserved.'
    Set-SfdTip $install 'Review the destination and changed-file count before writing. Keep the card connected until success is shown.'
    $window.Add_FormClosing({ param($sender,$eventArgs) if (-not $choose.Enabled) { $eventArgs.Cancel=$true } })
    $choose.Add_Click({
        $picker=New-Object Windows.Forms.FolderBrowserDialog; $picker.Description='Select the GSG SD-card root (contains Games and bin)'; $picker.ShowNewFolderButton=$false
        try {
            if ($picker.ShowDialog($window) -ne 'OK') { return }
            $install.Enabled=$false; $pathBox.Text=$picker.SelectedPath
            $plan=Install-GsgPackage -Package $package -Card $pathBox.Text -Artwork $art -CheckOnly
            $info.Text="$($plan.Game)`nDestination: $($plan.Card)`n$($plan.Changes) changed files; $($plan.Replacements) existing files will be backed up."
            $install.Enabled=$true
        } catch { $info.Text=$_.Exception.Message }
        finally { $picker.Dispose() }
    })
    $install.Add_Click({
        try {
            $plan=Install-GsgPackage -Package $package -Card $pathBox.Text -Artwork $art -CheckOnly
            if ([Windows.Forms.MessageBox]::Show($window,"Install $($plan.Game) to $($plan.Card)?`n$($plan.Changes) files change. $($plan.Replacements) originals will be backed up.",'Install game?','YesNo','Question') -ne 'Yes') { return }
            $install.Enabled=$false; $choose.Enabled=$false; $window.UseWaitCursor=$true; $info.Text='Installing and verifying files. Keep the card connected.'; $window.Refresh()
            $result=Install-GsgPackage -Package $package -Card $pathBox.Text -Artwork $art -Replace -Progress {
                param($percent,$stage)
                $info.Text="$stage ($percent%). Keep the card connected."; $window.Refresh(); [Windows.Forms.Application]::DoEvents()
            }
            $info.Text="Installed successfully. Safely eject the card and restart the GSG community menu.`nBackup: $($result.Backup)"
        } catch { $info.Text=$_.Exception.Message; $install.Enabled=$true }
        finally { $choose.Enabled=$true; $window.UseWaitCursor=$false }
    })
    try { if ($ValidateUi) { if ($install.Enabled -or $window.Visible) { throw 'Installer initial state is incorrect.' }; 'Installer UI checks passed without displaying a window.' } else { $null=$window.ShowDialog() } }
    finally { $script:tips.Dispose(); $window.Dispose() }
}
