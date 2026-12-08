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
