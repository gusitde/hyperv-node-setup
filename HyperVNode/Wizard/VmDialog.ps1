# The window in which the VMs of a move are marked. Every VM is a row. A VM with a critical finding
# is shown faded with its reason in the last column, and it cannot be marked. Under the list one
# line adds up what the marked VMs take of this server; a mark that would overfill it is refused,
# and the line says why. The rules are in Move/Budget.ps1: the window only shows them.

# The window that is open now, for its handler: @{ Guard; Ui }. $null when none is open.
$script:VmDialog = $null

# The cells of one row: the VM, where it is, its state, its disks, its memory, its virtual
# processors, its switches and its note.
function Get-VmDialogCells {
    param($Row, [string]$Note)
    return @("$($Row.name)", "$($Row.computer)", "$($Row.state)", (Format-GB $Row.usedGB), "$(Format-Number $Row.memNeedGB 1) GB", "$($Row.cpu)",
        "$($Row.switches)", $Note)
}

# The list: one row per VM with a check box, the columns above. A row that cannot be marked is
# faded. A name that Windows gave is shown cleaned (ConvertTo-ShownText).
function New-VmDialogList {
    param($Guard)
    $list = New-Object System.Windows.Forms.ListView
    $list.View = [System.Windows.Forms.View]::Details
    $list.CheckBoxes = $true; $list.FullRowSelect = $true; $list.MultiSelect = $false; $list.HideSelection = $true
    $list.SetBounds(12, 38, 956, 330)
    $list.Font = New-Object System.Drawing.Font('Consolas', 10)
    $columns = @(@('VM', 240), @('On', 90), @('State', 75), @('Disks', 85), @('Memory', 80), @('CPUs', 50), @('Switch', 230), @('Note', 1400))
    foreach ($c in $columns) { $null = $list.Columns.Add("$($c[0])", [int]$c[1]) }
    for ($i = 0; $i -lt @($Guard.Rows).Count; $i++) {
        $cells = @(Get-VmDialogCells -Row $Guard.Rows[$i] -Note "$($Guard.Notes[$i])" | ForEach-Object { ConvertTo-ShownText "$_" })
        $item = New-Object System.Windows.Forms.ListViewItem("$($cells[0])")
        foreach ($cell in @($cells | Select-Object -Skip 1)) { $null = $item.SubItems.Add("$cell") }
        if ($Guard.Off.ContainsKey($i)) { $item.ForeColor = [System.Drawing.SystemColors]::GrayText }
        $null = $list.Items.Add($item)
    }
    return $list
}

# The line under the list, two lines high.
function New-VmDialogStatus {
    param([string]$Text)
    $status = New-Object System.Windows.Forms.Label
    $status.Text = $Text
    $status.SetBounds(12, 374, 956, 40)
    return $status
}

# Makes the window: its line of text, the list, the line of the sums and the buttons. Returns
# @{ Form; Text; List; Status; Ok; Cancel }; or nothing, after the INFO line, when no window can be
# made here.
function New-VmDialogWindow {
    param([string]$Title, [string]$Label, $Guard)
    try {
        Add-Type -AssemblyName System.Windows.Forms, System.Drawing -ErrorAction Stop
        $form = New-MarkDialogForm -Title $Title
        $form.ClientSize = New-Object System.Drawing.Size(980, 462)
        $text = New-MarkDialogLabel -Label $Label
        $text.SetBounds(12, 10, 956, 22)
        $list = New-VmDialogList -Guard $Guard
        $status = New-VmDialogStatus -Text (Get-MoveMarkStatus -Guard $Guard -Marked @())
        $buttons = New-MarkDialogButtons
        $buttons.Ok.SetBounds(786, 422, 85, 30)
        $buttons.Cancel.SetBounds(883, 422, 85, 30)
        $form.Controls.Add($status)
        return @{ Form = $form; Text = $text; List = $list; Status = $status; Ok = $buttons.Ok; Cancel = $buttons.Cancel }
    }
    catch {
        Write-MarkDialogUnavailable
        return $null
    }
}

# One click on a check box, before the box changes ($Arg.NewValue is what it would become). $State
# is the open window (@{ Guard; Ui }). A mark that the rules refuse is taken back, and the line under
# the list says why in red. Else the line shows the new sums, and OK is on while at least one VM is
# marked.
function Set-VmDialogCheck {
    param($State, $Src, $Arg)
    $s = $State
    if (-not $s) { return }
    $marked = @($Src.CheckedIndices | ForEach-Object { [int]$_ })
    $index = [int]$Arg.Index
    $status = $s.Ui.Status
    if ($Arg.NewValue -eq [System.Windows.Forms.CheckState]::Checked) {
        $answer = Get-MoveMarkAnswer -Guard $s.Guard -Index $index -Marked $marked
        if (-not $answer.Allow) {
            $Arg.NewValue = $Arg.CurrentValue
            $status.ForeColor = [System.Drawing.Color]::Firebrick
            $status.Text = $answer.Text
            return
        }
        $marked = @($marked) + @($index)
    }
    else { $marked = @($marked | Where-Object { $_ -ne $index }) }
    $status.ForeColor = [System.Drawing.SystemColors]::ControlText
    $status.Text = Get-MoveMarkStatus -Guard $s.Guard -Marked $marked
    $s.Ui.Ok.Enabled = (@($marked).Count -ge 1)
}

# The window with every VM of the list. Returns @{ Indexes; Cancelled; Shown }: Indexes are lines
# of $Guard.Lines; Shown is $false where no window can be shown (the caller uses the console list).
function Show-VmMarkDialog {
    param([string]$Title, [string]$Label, $Guard)
    $none = @{ Indexes = @(); Cancelled = $false; Shown = $false }
    if (-not (Test-DesktopDialog)) { return $none }
    $ui = New-VmDialogWindow -Title $Title -Label $Label -Guard $Guard
    if (-not $ui) { return $none }
    $script:VmDialog = @{ Guard = $Guard; Ui = $ui }
    try {
        # The handler belongs to the module (no closure): it reads the open window from $script:VmDialog.
        $ui.List.Add_ItemCheck({ param($src, $e) try { Set-VmDialogCheck -State $script:VmDialog -Src $src -Arg $e } catch { $e.NewValue = $e.CurrentValue } })
        Write-DetailLog -Kind 'ASK' -Text ("$Title`: $Label (a window)`n" + (@($Guard.Lines) -join "`n"))
        $answer = Show-MarkDialogWindow -Ui $ui -None $none
    }
    catch { Write-MarkDialogUnavailable; return $none }
    finally { $script:VmDialog = $null }
    if (-not $answer.Shown) { return $answer }
    return (Write-DetailMarked -Lines $Guard.Lines -Answer $answer)
}
