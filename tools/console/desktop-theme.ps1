# Classic QBasic palette; shared by the compiler and its settings dialogs.
function Set-SfdQBasicTheme($Control) {
    $blue = [Drawing.Color]::FromArgb(0, 0, 170)
    $text = [Drawing.Color]::FromArgb(192, 192, 192)
    $Control.BackColor = $blue
    $Control.ForeColor = $text
    $Control.Font = New-Object Drawing.Font('Consolas', $Control.Font.Size, $Control.Font.Style)
    if ($Control -is [Windows.Forms.Button]) {
        $Control.UseVisualStyleBackColor = $false
        $Control.FlatStyle = 'Flat'
        $Control.BackColor = $text
        $Control.ForeColor = $blue
        $Control.FlatAppearance.BorderColor = [Drawing.Color]::White
        $Control.FlatAppearance.MouseOverBackColor = [Drawing.Color]::FromArgb(85,255,255)
        $Control.FlatAppearance.MouseDownBackColor = [Drawing.Color]::White
        $Control.AutoSize = $true
        $Control.AutoSizeMode = 'GrowOnly'
    } elseif ($Control -is [Windows.Forms.TextBoxBase]) {
        $Control.BackColor = [Drawing.Color]::FromArgb(0,0,128)
        $Control.ForeColor = [Drawing.Color]::White
        $Control.BorderStyle = 'FixedSingle'
    } elseif ($Control -is [Windows.Forms.ComboBox]) {
        $Control.BackColor = $text
        $Control.ForeColor = $blue
        $Control.FlatStyle = 'Flat'
    } elseif ($Control -is [Windows.Forms.TabPage]) {
        $Control.UseVisualStyleBackColor = $false
    }
    foreach ($child in $Control.Controls) { Set-SfdQBasicTheme $child }
}
