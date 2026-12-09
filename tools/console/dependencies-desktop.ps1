function Show-SfdDependencies($Owner, $Plan, [switch]$ValidateUi) {
    $dialog = New-Object Windows.Forms.Form
    $dialog.Text = 'Game dependency diagnostics'
    $dialog.Size = New-Object Drawing.Size(1060, 600)
    $dialog.MinimumSize = New-Object Drawing.Size(730, 420)
    $dialog.StartPosition = 'CenterParent'
    $layout = New-Object Windows.Forms.TableLayoutPanel
    $layout.Dock = 'Fill'
    $layout.RowCount = 4
    $layout.ColumnCount = 1
    $layout.Padding = 12
    $null = $layout.RowStyles.Add((New-Object Windows.Forms.RowStyle('AutoSize')))
    $null = $layout.RowStyles.Add((New-Object Windows.Forms.RowStyle('Percent', 100)))
    $null = $layout.RowStyles.Add((New-Object Windows.Forms.RowStyle('Absolute', 70)))
    $null = $layout.RowStyles.Add((New-Object Windows.Forms.RowStyle('AutoSize')))
    $dialog.Controls.Add($layout)
    $hint = New-TextLabel 'File references and warnings for the selected BASIC program.'
    $layout.Controls.Add($hint, 0, 0)

    $grid = New-Object Windows.Forms.DataGridView
    $grid.Dock = 'Fill'
    $grid.ReadOnly = $true
    $grid.AllowUserToAddRows = $false
    $grid.AllowUserToDeleteRows = $false
    $grid.RowHeadersVisible = $false
    $grid.AutoSizeColumnsMode = 'Fill'
    $grid.AutoSizeRowsMode = 'AllCells'
    $grid.DefaultCellStyle.WrapMode = 'True'
    foreach ($column in @('Source location', 'File reference', 'Located file', 'Status')) {
        $null = $grid.Columns.Add($column, $column)
    }
    $layout.Controls.Add($grid, 0, 1)
    $messages = New-Object Windows.Forms.TextBox
    $messages.Multiline = $true
    $messages.ReadOnly = $true
    $messages.ScrollBars = 'Vertical'
    $messages.Dock = 'Fill'
    $layout.Controls.Add($messages, 0, 2)
    $buttons = New-FlowRow
    $rescan = New-ActionButton 'Rescan' 110
    $close = New-ActionButton 'Close' 110
    $buttons.Controls.Add($rescan)
    $buttons.Controls.Add($close)
    $layout.Controls.Add($buttons, 0, 3)
    $dialog.CancelButton = $close

    function Update-DiagnosticGrid {
        $grid.Rows.Clear()
        $report = Get-SfdDependencyDiagnostics $Plan
        $warningCount = $report.scan_warnings.Count
        foreach ($finding in $report.findings) {
            $status = if ($finding.warning) { $finding.warning } else { $finding.status }
            $location = "$($finding.file):$($finding.line) [$($finding.kind)]"
            if ($finding.possible) { $location += ' (conditional)' }
            $index = $grid.Rows.Add([object[]]@($location, [string]$finding.expression, [string]$finding.path, [string]$status))
            if ($finding.warning) {
                $warningCount++
                $grid.Rows[$index].DefaultCellStyle.ForeColor = [Drawing.Color]::FromArgb(255, 85, 85)
            }
        }
        $messages.Text = "$($report.findings.Count) file references. $warningCount warnings."
        if ($report.scan_warnings.Count) { $messages.AppendText("`r`n" + ($report.scan_warnings -join "`r`n")) }
    }

    $rescan.Add_Click({ try { Update-DiagnosticGrid } catch { $messages.Text = $_.Exception.Message } })
    $close.Add_Click({ $dialog.Close() })
    Set-SfdQBasicTheme $dialog
    try {
        Update-DiagnosticGrid
        if ($ValidateUi) {
            if (-not $grid.ReadOnly -or -not $grid.Rows.Count -or $messages.Text -notmatch '[1-9]\d* warnings') {
                throw 'Dependency diagnostics must display references and warnings in a read-only grid.'
            }
        } else { $null = $dialog.ShowDialog($Owner) }
    } finally { $dialog.Dispose() }
}
