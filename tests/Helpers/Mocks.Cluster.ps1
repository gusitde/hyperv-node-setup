# Mocks of the cluster side: finding the cluster, the nodes' ports, Active Directory, the tickets, the transfer test.
# Add-DirectoryDelegation changes the world's accounts (and logs "NAME +n flag=..." in HVAdCalls); the world
# flag AdFail ('*' or one account name) makes it throw. ASCII only.

# The short upper-case name of a computer: AZL-N1 for azl-n1.corp.example.
function global:Get-HVShortName { param([string]$Name) return ("$Name" -split '\.')[0].ToUpper() }

# What the directory answers for an account that does not exist.
function global:New-HVAdMissing {
    param([string]$Short)
    return @{ Found = $false; Error = "no computer account named $Short was found in Active Directory"; Name = $Short; Dns = ''; Dn = ''
        Uac = [int64]0; Targets = @() }
}

# Add-DirectoryDelegation: the targets are added and the flag is set on the account. Returns what the real one
# returns: @{ Added = <the names that were not there yet>; FlagSet = <the flag was off and is on now> }.
function global:Set-HVDelegation {
    param([string]$Name, [string[]]$Spns, $Flag)
    $short = Get-HVShortName -Name $Name
    $global:HVAdCalls = @($global:HVAdCalls) + "$short +$(@($Spns).Count) flag=$Flag"
    $fail = $global:HVWorld.AdFail
    if ($fail -and ($fail -eq '*' -or $fail -eq $short)) { throw 'Insufficient access rights to perform the operation.' }
    $r = $global:HVWorld.AD[$short]
    $added = @($Spns | Where-Object { $s = $_; @($r.Targets | Where-Object { $_ -ieq $s }).Count -eq 0 })
    $flagSet = ($Flag -and (([int64]$r.Uac -band 0x1000000) -eq 0))
    foreach ($s in $added) { $r.Targets = @($r.Targets) + $s }
    if ($Flag) { $r.Uac = [int64]$r.Uac -bor 0x1000000 }
    return @{ Added = @($added); FlagSet = [bool]$flagSet }
}

# What the stand-in directory lets an account write on a computer account (Get-DirectoryWriteRights). The world
# key NoWrite maps the name of the account that asks ('' = the signed-in account) to the computer accounts it may
# not write: a list of short names, '*' for all of them, or 'unread' when it cannot be read. Every question is noted
# in HVWriteAsked as "who>ACCOUNT".
function global:Get-HVWriteRights {
    param([string]$Name, $Credential)
    $who = ''
    if ($Credential) { $who = "$($Credential.UserName)" }
    $short = Get-HVShortName -Name $Name
    $global:HVWriteAsked = @($global:HVWriteAsked) + "$who>$short"
    $no = @()
    if ($global:HVWorld.NoWrite -and $global:HVWorld.NoWrite.ContainsKey($who)) { $no = @($global:HVWorld.NoWrite[$who]) }
    if ($no -contains 'unread') { return @{ Known = $false; Targets = $false; Flags = $false; Why = 'Active Directory could not be asked (Stub)' } }
    $may = -not ($no -contains '*' -or $no -contains $short)
    return @{ Known = $true; Targets = $may; Flags = $may; Why = '' }
}

# The sign-in of another account at the stand-in directory (Test-DirectorySignIn): '' when it works. The world key
# SignInFault maps an account name to the sentence of its failed sign-in. Every sign-in is noted in HVSignIns.
function global:Get-HVSignIn {
    param($Credential)
    $who = "$($Credential.UserName)"
    $global:HVSignIns = @($global:HVSignIns) + $who
    if ($global:HVWorld.SignInFault -and $global:HVWorld.SignInFault.ContainsKey($who)) { return "$($global:HVWorld.SignInFault[$who])" }
    return ''
}

# The stand-ins of the day-0 validation.
function global:Install-HVMocksDayZero {
    # The day-0 validation: the versions of the VMs on a node (world key NodeVMVersions: full name of the node -> list; 'throw' fails
    # the read), and the versions this server runs (world key HostVMVersions; the default is what Windows Server 2022 runs).
    Mock Get-NodeVMVersions {
        $said = $null
        if ($global:HVWorld.NodeVMVersions) { $said = $global:HVWorld.NodeVMVersions["$Fqdn".ToLower()] }
        if ("$said" -eq 'throw') { throw 'the node could not be read' }
        if ($null -eq $said) { return @('9.0', '10.0') }
        return @($said)
    }
    Mock Get-HostVMVersions {
        if ($global:HVWorld.HostVMVersions) { return $global:HVWorld.HostVMVersions }
        return @{ Versions = @('8.0', '8.1', '8.2', '8.3', '9.0', '9.1', '9.2', '9.3', '10.0'); How = 'Hyper-V on this server says so' }
    }
    # The rights on the nodes that step 2.2a and the day-0 validation read: the administrators' share of a node opens unless the
    # world key ShareClosed names the node, and Active Directory lets a server act for the account unless AccountBlock says otherwise.
    Mock Test-NodeAdminShare { -not (@($global:HVWorld.ShareClosed) -contains (Get-HVShortName -Name $Fqdn)) }
    Mock Get-MoveAccountBlock { if ($global:HVWorld.AccountBlock) { $global:HVWorld.AccountBlock } else { @{ Why = ''; Unread = '' } } }
    Mock Get-HostBuild { if ($global:HVWorld.HostBuild) { [int]$global:HVWorld.HostBuild } else { 20348 } }
}

function global:Install-HVMocksDirectory {
    Mock Get-CurrentAccount { $global:HVWorld.Account }
    Mock Get-DirectoryClusterMachines { Add-HVCall 'Get-DirectoryClusterMachines'; @($global:HVWorld.AdClusterMachines) }
    Mock Get-DirectoryComputer {
        Add-HVCall 'Get-DirectoryComputer'
        $short = Get-HVShortName -Name $Name
        if ($global:HVWorld.AD.ContainsKey($short)) { return $global:HVWorld.AD[$short] }
        return (New-HVAdMissing -Short $short)
    }
    Mock Add-DirectoryDelegation { Add-HVCall 'Add-DirectoryDelegation'; Set-HVDelegation -Name $Name -Spns $Spns -Flag $Flag }
    Mock Get-WritableDomainController { 'dc01.corp.example' }
    Mock Get-OtherDomainController { 'dc02.corp.example' }
    Mock Get-AccountDelegationBlock { '' }
    Mock Get-DelegationTargets { $global:HVWorld.Delegation }
    Mock Get-DirectoryWriteRights { Get-HVWriteRights -Name $Name -Credential $Credential }
    Mock Test-DirectorySignIn { Get-HVSignIn -Credential $Credential }
    Install-HVMocksDayZero
    Mock Get-DirectoryDelegationAdmin { if ($global:HVWorld.WriterAdmin) { "$($global:HVWorld.WriterAdmin)" } else { 'yes' } }
}

function global:Install-HVMocksReach {
    Mock Test-TcpPort {
        Add-HVCall 'Test-TcpPort'
        $k = ("$ComputerName".ToLower() + ':' + $Port)
        if ($global:HVWorld.Ports.ContainsKey($k)) { [bool]$global:HVWorld.Ports[$k] } else { $true }
    }
    Mock Test-InboundPortOpen {
        Add-HVCall 'Test-InboundPortOpen'
        if ($global:HVWorld.PortsBlocked -contains $Port) { return 'blocked' }
        if ($global:HVWorld.PortsClosed -contains $Port) { return 'closed' }
        return 'open'
    }
    Mock Get-PathLatency { Add-HVCall 'Get-PathLatency'; 0.8 }
}

# The transfer test (phase 3, only after a yes): the world key Transfer when set, else a measured result.
# Nothing is written to a disk.
function global:Get-HVTransferResult {
    param([string]$NodeName)
    if ($global:HVWorld.Transfer) { return $global:HVWorld.Transfer }
    return [ordered]@{ measured = $true; node = $NodeName; sizeMB = 1024; diskWriteMBps = 310.5; uploadMBps = 905.2
        downloadMBps = 880.4; error = ''; left = @() }
}

function global:Install-HVMocksCluster {
    Install-HVMocksDirectory
    Install-HVMocksReach
    Mock Measure-TransferPath { Add-HVCall 'Measure-TransferPath'; Get-HVTransferResult -NodeName $NodeName }
    Mock Invoke-TicketPurge { Add-HVCall 'Invoke-TicketPurge'; $true }
    Mock Find-Cluster {
        Add-HVCall 'Find-Cluster'
        if ($global:HVWorld.ClusterResult) { return $global:HVWorld.ClusterResult }
        return @{ Error = "'$Name' was not found in DNS."; Name = ''; Fqdn = ''; Domain = ''; AdDomain = ''; Nodes = @() }
    }
}
