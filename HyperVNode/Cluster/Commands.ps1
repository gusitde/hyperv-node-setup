# The changes of phase 2 as commands for a domain administrator: shown with each account step, and
# saved as a file when Active Directory refuses the account that runs the wizard.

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

# The changes that are still open, as a file of commands for a domain administrator.
function Get-DelegationCommands {
    param($Link, [object[]]$Changes)
    $hostName = ConvertTo-ShownText "$($Link.HostName)"
    $lines = @(
        "# Constrained delegation for Hyper-V live migration between $hostName and the cluster $(ConvertTo-ShownText "$($Link.Cluster.Name)"), both ways.",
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
