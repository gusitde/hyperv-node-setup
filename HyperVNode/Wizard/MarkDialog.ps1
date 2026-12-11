# The window with check boxes in which ports or a place are marked.

# Says that no window could be shown: the caller then uses the console list.
function Write-MarkDialogUnavailable {
    Write-Line 'INFO' 'No window could be shown; the console list is used instead.'
}

# The empty window: fixed size, on top of the other windows, in the middle of the screen.
function New-MarkDialogForm {
    param([string]$Title)
    $form = New-Object System.Windows.Forms.Form
    $form.Text = $Title
    $form.StartPosition = 'CenterScreen'; $form.TopMost = $true; $form.FormBorderStyle = 'FixedDialog'
    $form.MaximizeBox = $false; $form.MinimizeBox = $false; $form.ClientSize = New-Object System.Drawing.Size(900, 320)
    return $form
}

# The line of text above the list.
function New-MarkDialogLabel {
    param([string]$Label)
    $text = New-Object System.Windows.Forms.Label
    $text.Text = $Label
    $text.SetBounds(12, 10, 876, 22)
    return $text
}

# The list with one check box per line; a line wider than the list can be scrolled to. A line holds
# names that Windows gave (a disk, a port): it is shown cleaned (ConvertTo-ShownText).
function New-MarkDialogList {
    param([string[]]$Lines)
    $shown = @($Lines | ForEach-Object { ConvertTo-ShownText "$_" })
    $list = New-Object System.Windows.Forms.CheckedListBox
    $list.CheckOnClick = $true; $list.SetBounds(12, 38, 876, 226)
    $list.Font = New-Object System.Drawing.Font('Consolas', 10)
    foreach ($l in $shown) { $null = $list.Items.Add($l) }
    $longest = @($shown | Sort-Object Length -Descending | Select-Object -First 1)
    if ($longest.Count -gt 0) {
        $list.HorizontalScrollbar = $true
        $list.HorizontalExtent = [System.Windows.Forms.TextRenderer]::MeasureText("$($longest[0])", $list.Font).Width + 40
    }
    return $list
}

# The OK button, off until a line is marked, and the Cancel button. Returns @{ Ok; Cancel }.
function New-MarkDialogButtons {
    $ok = New-Object System.Windows.Forms.Button
    $ok.Text = 'OK'; $ok.SetBounds(706, 278, 85, 30); $ok.Enabled = $false; $ok.DialogResult = [System.Windows.Forms.DialogResult]::OK
    $cancel = New-Object System.Windows.Forms.Button
    $cancel.Text = 'Cancel'; $cancel.SetBounds(803, 278, 85, 30); $cancel.DialogResult = [System.Windows.Forms.DialogResult]::Cancel
    return @{ Ok = $ok; Cancel = $cancel }
}

# Makes the window, its line of text, its list and its buttons. Returns @{ Form; Text; List; Ok;
# Cancel }; or nothing, after the INFO line, when no window can be made here.
function New-MarkDialogWindow {
    param([string]$Title, [string]$Label, [string[]]$Lines)
    try {
        Add-Type -AssemblyName System.Windows.Forms, System.Drawing -ErrorAction Stop
        $form = New-MarkDialogForm -Title $Title
        $text = New-MarkDialogLabel -Label $Label
        $list = New-MarkDialogList -Lines $Lines
        $buttons = New-MarkDialogButtons
        return @{ Form = $form; Text = $text; List = $list; Ok = $buttons.Ok; Cancel = $buttons.Cancel }
    }
    catch {
        Write-MarkDialogUnavailable
        return $null
    }
}

# Puts the controls on the window and shows it. Returns the answer @{ Indexes; Cancelled; Shown };
# or $None, after the INFO line, when the window cannot be shown.
function Show-MarkDialogWindow {
    param($Ui, $None)
    $form = $Ui.Form; $list = $Ui.List
    try {
        $form.Controls.AddRange(@($Ui.Text, $list, $Ui.Ok, $Ui.Cancel))
        $form.AcceptButton = $Ui.Ok; $form.CancelButton = $Ui.Cancel
        try {
            if ($form.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) { return @{ Indexes = @(); Cancelled = $true; Shown = $true } }
            return @{ Indexes = @($list.CheckedIndices | ForEach-Object { [int]$_ }); Cancelled = $false; Shown = $true }
        }
        finally { $form.Dispose(); Reset-WindowContext }
    }
    catch {
        Write-MarkDialogUnavailable
        return $None
    }
}

# A window with one check box per line; OK only with 1 to $Max lines marked. Returns
# @{ Indexes; Cancelled; Shown }.
function Show-MarkDialog {
    param([string]$Title, [string]$Label, [string[]]$Lines, [int]$Max)
    $none = @{ Indexes = @(); Cancelled = $false; Shown = $false }
    if (-not (Test-DesktopDialog)) { return $none }
    $ui = New-MarkDialogWindow -Title $Title -Label $Label -Lines $Lines
    if (-not $ui) { return $none }
    $list = $ui.List; $ok = $ui.Ok
    # The handler stays in this function and in this form (a test cuts its text out and runs it). It
    # reads $Max and $ok of this function: the closure takes the variables of the place it is made in.
    try { $list.Add_ItemCheck({
        param($src, $e)
        if ($Max -eq 1 -and $e.NewValue -eq [System.Windows.Forms.CheckState]::Checked) {
            foreach ($j in @($src.CheckedIndices)) { if ([int]$j -ne $e.Index) { $src.SetItemChecked([int]$j, $false) } }
            $ok.Enabled = $true
            return
        }
        $count = $src.CheckedItems.Count
        if ($e.NewValue -eq [System.Windows.Forms.CheckState]::Checked) { $count++ } else { $count-- }
        if ($count -gt $Max) { $e.NewValue = $e.CurrentValue; $count = $src.CheckedItems.Count }
        $ok.Enabled = ($count -ge 1 -and $count -le $Max)
    }.GetNewClosure()) }
    catch { Write-MarkDialogUnavailable; return $none }
    Write-DetailLog -Kind 'ASK' -Text ("$Title`: $Label (a window, at most $Max)`n" + (@($Lines) -join "`n"))
    $answer = Show-MarkDialogWindow -Ui $ui -None $none
    if (-not $answer.Shown) { return $answer }
    return (Write-DetailMarked -Lines $Lines -Answer $answer)
}
