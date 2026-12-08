# The changes of phase 2 as commands for a domain administrator: shown with each account step, and
# saved as a file when Active Directory refuses the account that runs the wizard. The file names the
# run that wrote it, and a later run of phase 2 sets it aside.

# One change as the commands a domain administrator would type (ActiveDirectory module). The
# wizard does the same through ADSI and needs no module. Every name is written as a quoted literal:
# the file is run by a domain administrator, so a name must never be able to act as a command.
function Get-DelegationCommandLines {
    param($Change)
    $lines = @()
    $account = ConvertTo-QuotedLiteral ("$($Change.Account)" + '$')
    if (@($Change.Add).Count -gt 0) {
        $names = (@($Change.Add) | ForEach-Object { ConvertTo-QuotedLiteral "$_" }) -join ', '
        $lines += "Set-ADComputer -Identity $account -Add @{ 'msDS-AllowedToDelegateTo' = $names }"
    }
    if ($Change.Flag) { $lines += "Set-ADAccountControl -Identity $account -TrustedToAuthForDelegation `$true" }
    return $lines
}

# The run that wrote the file, as its comment lines: when, on which host, for which cluster, and
# the nodes that confirmed themselves in that run. The file holds for that run only: a later run of
# phase 2 sets it aside (Move-DelegationCommandsAside).
function Get-DelegationCommandsRun {
    param($Link, [string]$HostName)
    $cluster = ConvertTo-ShownText "$($Link.Cluster.Name)"
    $nodes = @(@($Link.Nodes) | Where-Object { $_ -and -not $_.Unasked } | ForEach-Object { ConvertTo-ShownText "$($_.Name)" })
    $confirmed = 'none'
    if ($nodes.Count -gt 0) { $confirmed = $nodes -join ', ' }
    return @("# Saved $(Get-TimeStamp) on $HostName by phase 2, for the cluster $cluster.",
        "# The nodes that confirmed themselves in that run as nodes of $cluster`: $confirmed.",
        '# These commands hold for that run only: a later run of phase 2 sets this file aside as a file that ends in .old. Never run that one.')
}

# The changes that are still open, as a file of commands for a domain administrator.
function Get-DelegationCommands {
    param($Link, [object[]]$Changes)
    $hostName = ConvertTo-ShownText "$($Link.HostName)"
    $lines = @(
        "# Constrained delegation for Hyper-V live migration between $hostName and the cluster $(ConvertTo-ShownText "$($Link.Cluster.Name)"), both ways.")
    $lines += @(Get-DelegationCommandsRun -Link $Link -HostName $hostName)
    $lines += @(
        '# Run in PowerShell with the ActiveDirectory module (a domain controller has it), as a member of Domain Admins.',
        '# Read every line first: each one names the computer account it changes and the names it adds.',
        '')
    foreach ($change in @($Changes)) { $lines += @(Get-DelegationCommandLines -Change $change) }
    $lines += ''
    $lines += "# Then, on $hostName`: start Setup-HyperVNode.ps1 and choose phase 2 again."
    $lines += '# It reads every account back, refreshes the Kerberos tickets of that host and checks each node.'
    return $lines
}

# Saves the open changes next to the script. Returns the file, or '' when it could not be written.
function Save-DelegationCommands {
    param($Link, [object[]]$Changes)
    $path = Get-OutputPath -Name 'HyperV-Node.delegation-commands.txt'
    try { Get-DelegationCommands -Link $Link -Changes $Changes | Set-Content -LiteralPath $path -Encoding UTF8 -ErrorAction Stop; return $path }
    catch { return '' }
}

# Sets aside the commands file of an earlier run, so that it never looks current: it is renamed with
# the ending .old (an older .old is replaced). Phase 2 calls it when its run passed the identity
# check and reaches the dry run, and when the identity check refused the link. An INFO line says so;
# a file that cannot be set aside is a WARN line. Without such a file nothing happens.
function Move-DelegationCommandsAside {
    $path = Get-OutputPath -Name 'HyperV-Node.delegation-commands.txt'
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return }
    $old = "$path.old"
    try {
        if (Test-Path -LiteralPath $old) { Remove-Item -LiteralPath $old -Force -ErrorAction Stop }
        Move-Item -LiteralPath $path -Destination $old -ErrorAction Stop
        Write-Line 'INFO' ("The commands for a domain administrator that an earlier run saved were set aside: $path is now $old. " +
            'They may no longer fit the cluster: do not run them.')
    }
    catch {
        $why = ("$($_.Exception.Message)" -split "`r?`n")[0]
        Write-Line 'WARN' ("The commands file of an earlier run, $path, could not be set aside ($why). " +
            'It may no longer fit the cluster: do not run it, delete it.')
    }
}
