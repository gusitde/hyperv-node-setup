# The call log of a test: which commands the product called, and what it printed. ASCII only.

# The commands that change something. A dry run, a check and a session that cannot ask must call none.
$global:HVChangingCmdlets = @(
    'Set-Disk', 'Initialize-Disk', 'New-Partition', 'Format-Volume', 'Install-WindowsFeature',
    'Set-VMHost', 'Enable-VMMigration', 'Add-VMMigrationNetwork', 'New-NetFirewallRule',
    'Enable-NetFirewallRule', 'New-VMSwitch', 'New-VM', 'Set-VM', 'Set-VMProcessor',
    'Add-VMDvdDrive', 'Set-VMDvdDrive', 'Set-VMFirmware', 'Restart-Computer', 'Copy-IsoToDataVolume',
    'Rename-NetAdapter', 'Set-NetAdapterAdvancedProperty', 'Set-VMNetworkAdapterVlan', 'Remove-VMSwitch',
    'New-NetIPAddress', 'New-NetRoute', 'Set-NetIPInterface', 'Set-DnsClientServerAddress', 'Set-Partition',
    'Add-VMNetworkAdapter', 'Add-DirectoryDelegation', 'Invoke-TicketPurge', 'Measure-TransferPath')

function global:Add-HVCall { param([string]$Name) [void]$global:HVCalls.Add($Name) }
function global:Get-HVChangeCalls { return @($global:HVCalls | Where-Object { $global:HVChangingCmdlets -contains $_ }) }
function global:Get-HVCallCount { param([string]$Name) return @($global:HVCalls | Where-Object { $_ -eq $Name }).Count }

# The position of the first call of each name in order; the order of a chain of calls.
function global:Test-HVCallOrder {
    param([string[]]$Chain)
    $calls = @($global:HVCalls)
    $prev = -1
    foreach ($name in $Chain) {
        $at = [array]::IndexOf($calls, $name)
        if ($at -le $prev) { return $false }
        $prev = $at
    }
    return $true
}

# Empties what a run printed and called, so that the next run in the same test starts clean.
# The world and the answer queues stay as they are.
function global:Clear-HVRun {
    $global:HVCalls.Clear(); $global:HVLines.Clear(); $global:HVConsole.Clear(); $global:HVPrompts.Clear()
    $global:HVAdCalls = @()
}

# The lines of the console that match a pattern (the console text of the run).
function global:Get-HVConsoleMatch { param([string]$Pattern) return @($global:HVConsole | Where-Object { $_ -match $Pattern }) }

# The status lines (Write-Line) that match a pattern: each is "STATUS text".
function global:Get-HVLineMatch { param([string]$Pattern) return @($global:HVLines | Where-Object { $_ -match $Pattern }) }

# Writes the console text of the run to a file (ASCII), for the scenario transcripts.
function global:Save-HVConsole {
    param([string]$Path)
    $null = [System.IO.Directory]::CreateDirectory((Split-Path -Parent $Path))
    $text = (($global:HVConsole -join "`n") + "`n")
    [System.IO.File]::WriteAllText($Path, $text, [System.Text.Encoding]::ASCII)
}
