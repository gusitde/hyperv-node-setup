# The pieces the questions use: dialogs, one question, what is already given.

# True when a window can be shown: a desktop (not Server Core, not over SSH), not a remote session, an STA thread.
function Test-DesktopDialog {
    if (-not (Test-DesktopSession)) { return $false }
    if (-not $env:windir) { return $false }
    if (-not (Test-Path -LiteralPath (Join-Path $env:windir 'explorer.exe'))) { return $false }
    if ($Host.Name -eq 'ServerRemoteHost' -or (Get-Variable -Name PSSenderInfo -ErrorAction SilentlyContinue)) { return $false }
    if ([System.Threading.Thread]::CurrentThread.GetApartmentState() -ne 'STA') { return $false }
    return $true
}

# Takes the synchronization context of Windows Forms off this thread. Windows Forms puts it there
# when the first window is made and leaves it there. A command of Windows that waits for its own
# background work then never ends in this PowerShell window: seen on a real server, where
# Install-WindowsFeature stayed at "Collecting data" and repeated "The plug-in for Hyper-V is
# taking more time to load than expected" after the ports window and the ISO window had been
# shown. Called after every window, and again right before Windows installs a feature.
function Reset-WindowContext {
    try { [System.Threading.SynchronizationContext]::SetSynchronizationContext($null) } catch { $null = $_ }
}

# A file window of Windows for one file: its title and the kind of file it shows. Returns the path
# that was chosen, or '' when no window can be shown or nothing was chosen.
function Show-FileDialog {
    param([string]$Title, [string]$Filter)
    if (-not (Test-DesktopDialog)) { return '' }
    try {
        Add-Type -AssemblyName System.Windows.Forms -ErrorAction Stop
        $dialog = New-Object System.Windows.Forms.OpenFileDialog
        $dialog.Title = $Title
        $dialog.Filter = $Filter
        $dialog.Multiselect = $false
        $owner = New-Object System.Windows.Forms.Form
        $owner.TopMost = $true
        try {
            if ($dialog.ShowDialog($owner) -eq [System.Windows.Forms.DialogResult]::OK) { return $dialog.FileName }
        }
        finally { $owner.Dispose(); $dialog.Dispose(); Reset-WindowContext }
    }
    catch { Write-Line 'INFO' 'No file window could be shown; type the path instead.' }
    return ''
}

# A folder window of Windows: its text, and the folder it shows first. Returns the folder that was
# chosen, or '' when no window can be shown or nothing was chosen.
function Show-FolderDialog {
    param([string]$Description, [string]$Start = '')
    if (-not (Test-DesktopDialog)) { return '' }
    try {
        Add-Type -AssemblyName System.Windows.Forms -ErrorAction Stop
        $dialog = New-Object System.Windows.Forms.FolderBrowserDialog
        $dialog.Description = $Description
        $dialog.ShowNewFolderButton = $false
        if ($Start) { $dialog.SelectedPath = $Start }
        $owner = New-Object System.Windows.Forms.Form
        $owner.TopMost = $true
        try {
            if ($dialog.ShowDialog($owner) -eq [System.Windows.Forms.DialogResult]::OK) { return $dialog.SelectedPath }
        }
        finally { $owner.Dispose(); $dialog.Dispose(); Reset-WindowContext }
    }
    catch { Write-Line 'INFO' 'No folder window could be shown; type the path instead.' }
    return ''
}

# The file window for the installation ISO of the test VM.
function Show-IsoDialog {
    return (Show-FileDialog -Title 'Choose the installation ISO for the VM' -Filter 'ISO images (*.iso)|*.iso')
}

# Asks one setting unless it was given: the question, why it is asked, then the answer line with
# the value that Enter keeps in [brackets]. Returns ok | cancelled | invalid.
function Request-Setting {
    param($Cfg, [string]$Key, [switch]$Force)
    if (-not $Force -and $Cfg.Given -contains $Key) { Write-DetailSettingGiven -Cfg $Cfg -Key $Key; return 'ok' }
    $spec = Get-SettingSpec $Key
    Clear-PendingInput
    Write-Question $spec.Ask
    if ($spec.Why) { Write-Explain $spec.Why }
    Write-DetailLog -Kind 'ASK' -Text "$($spec.Ask)"
    for ($try = 1; $try -le 3; $try++) {
        $shown = Format-SettingValue -Spec $spec -Value $Cfg.$Key
        $prompt = '  >'
        if ($shown) { $prompt = "  > [$shown]" } elseif ($spec.Required) { $prompt = '  > (Enter cancels)' }
        $answer = "$(Read-Answer $prompt)".Trim()
        if (-not $answer) {
            if ($shown -or -not $spec.Required) { return 'ok' }
            return 'cancelled'
        }
        $t = Test-SettingValue -Spec $spec -Value $answer
        if ($t.Ok) { $Cfg.$Key = $t.Value; return 'ok' }
        Write-Line 'WARN' $t.Reason
    }
    return 'invalid'
}

# True when a setting was given on the command line or in a settings file (way 2): a value of it that
# is refused then ends the run. A value that only the saved answers gave is asked again instead.
function Test-GivenFixed {
    param($Cfg, [string]$Key)
    return ($Cfg.Given -contains $Key -and @($Cfg.FromSaved) -notcontains $Key)
}

function Get-MaxConfigVersion {
    param([bool]$Running)
    if ($Running) {
        return (@(Get-VMHostSupportedVersion | ForEach-Object { [version]"$($_.Version)" }) | Sort-Object -Descending | Select-Object -First 1)
    }
    $build = [int](Get-CimInstance -ClassName Win32_OperatingSystem).BuildNumber
    if ($build -ge 26100) { return [version]'12.0' }
    if ($build -ge 20348) { return [version]'10.0' }
    if ($build -ge 17763) { return [version]'9.0' }
    return [version]'8.0'
}

# One port of the plan as its row in the PORTS table.
function ConvertTo-PortsTableRow {
    param($Port)
    $vlan = '-'
    if ([int]$Port.Vlan -gt 0) { $vlan = "$($Port.Vlan)" }
    return [pscustomobject]@{ '#' = $Port.Number; 'New name' = $Port.Target; Now = $Port.Current; Status = $Port.Status; Speed = $Port.Speed
        VLAN = $vlan; IPv4 = $Port.IPv4; Where = $Port.Location; Card = $Port.Card }
}

function Show-Ports {
    param([object[]]$Plan)
    Write-Table (@($Plan) | ForEach-Object { ConvertTo-PortsTableRow $_ })
}
