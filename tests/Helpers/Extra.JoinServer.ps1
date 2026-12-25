# The stand-in for task 18.2 of chapter 2: a server that was just installed, the first node of the new cluster, and what both answer
# to the read that compares them (Join/Read.ps1). It stands on the world of the guard (Extra.Guard.ps1: the old cluster AZL-OLD, whose
# nodes are the servers 1 to 3 of the plan) and on the one of task 18.1 (Extra.AddNode.ps1: what a node says of its cluster). No
# test reaches a real server, a real directory or Azure. Fictional names only. ASCII only.

# For the guard of chapter 2 (S-C2DRY-8 in Chapter2.DryRun.Tests.ps1): the wizard's own functions of step 18 with a changing verb.
$global:HVJoinOwn = @('New-JoinLine', 'Invoke-JoinReadStep', 'Invoke-JoinStorageStep', 'Set-JoinRest', 'New-JoinAzureLine', 'Set-JoinAzurePlan',
    'Add-JoinRoles', 'Invoke-JoinAzureStep', 'Set-JoinNetPlan', 'Invoke-JoinNetStep', 'Set-JoinNetSeen')

# One side as the read gives it: two ports of 10 Gbit/s for management and the VMs, two of 25 Gbit/s for storage, one without a link;
# eight data drives; its DNS and time servers; and that it reaches the other side.
function global:New-HVFitSide {
    param([string]$Address, [string]$Clock)
    $port = { param($name, $gb, $held, $route)
        @{ Name = $name; Kind = "Card of $gb Gbit"; Up = ($gb -gt 0); Speed = [long]$gb * 1000000000; Vlan = 0; Addresses = @($held); Route = $route } }
    $ports = @((& $port 'Port1' 10 @($Address) $true), (& $port 'Port2' 10 @() $false), (& $port 'Port3' 25 @() $false), (& $port 'Port4' 25 @() $false),
        (& $port 'Port5' 0 @() $false))
    $drives = @(1..6 | ForEach-Object { @{ Kind = 'HDD 1118 GB'; Health = 'Healthy'; CanPool = $true } })
    $drives += @(1..2 | ForEach-Object { @{ Kind = 'SSD 373 GB'; Health = 'Healthy'; CanPool = $true } })
    return @{ Build = '26100.34034'; Installed = '2026-12-17 12:00'; Version = '12.2606.1003'; Ports = $ports; Dns = @('10.10.50.2', '10.10.50.3')
        Time = @($Clock); TimeAt = @('10.10.50.2'); Drives = $drives; MemoryGB = 512; Cores = 64; Files = $true; Remote = $true }
}

# The world: AZL-NEW was formed from AZN-01 (service tag ABC1231, once OLD-N1). AZN-02 (ABC1232, once OLD-N2) was released, installed,
# cleared and registered, and fits in every line. The node names its time server by its name, the new server by its address.
# Fails: by the name of a part (Seen, Node, Machine, Account), the reason why its read fails. Asked: the reads, with the side that is
# to be reached from there.
function global:Set-HVFit {
    Set-HVGuard
    Set-HVNewSystem
    $global:HVNew.Who = @{ Name = 'AZN-02'; Tag = 'ABC1232'; Build = '10.0.26100'; Installed = '2026-12-17 12:00' }
    Set-HVJoin
    $w = $global:HVJoin
    $w.Known = @(@{ Name = 'AZL-NEW'; Place = 'OU=AZL-NEW,OU=Servers,DC=corp,DC=example' }, @{ Name = 'AZL-OLD'; Place = 'OU=Old,DC=corp,DC=example' })
    $w.Guesses = @('AZN-01', 'OLD-N1', 'OLD-N2', 'OLD-N3')
    $w.Of = @{ 'AZN-01' = 'AZL-NEW'; 'OLD-N2' = 'AZL-OLD'; 'OLD-N3' = 'AZL-OLD' }
    $w.Base = @{ Name = 'AZL-NEW'; Domain = 'corp.example'; Nodes = @(@{ Name = 'AZN-01'; State = 'Up'; Model = 'Server R1'; Serial = 'ABC1231' })
        Witness = @{ Kind = ''; State = '' }; Windows = 'Azure Stack HCI 24H2'; Build = '26100.34034' }
    $w.System = @{ Version = '12.2606.1003.205'; Initial = '12.2606.1003.205'; Package = '2.1.0.0'; Switchless = 'False' }
    $w.Azure.Subscription = '11111111-1111-1111-1111-111111111111'
    $w.Azure.Tenant = 'aaaaaaaa-0000-0000-0000-000000000001'
    $w.Azure.ResourceGroup = 'rg-azl-old'
    $w.Azure.Region = $w.Azure.Location = 'eastus'
    $w.Network.Address = '10.10.50.11'
    $w.Storage.Drives = @{ 'AZN-01' = @('6 x HDD 1118 GB', '2 x SSD 373 GB') }
    $marks = @{ Cluster = ''; Service = 'Stopped'; Start = 'Manual'; Database = $false; Domain = $false }
    $machine = @{ id = 'the-machine'; location = 'eastus'; properties = @{ status = 'Connected' }; identity = @{ principalId = 'the-identity' } }
    $global:HVFit = @{ Seen = (New-HVFitSide -Address '10.10.50.12' -Clock '10.10.50.2')
        Node = (New-HVFitSide -Address '10.10.50.11' -Clock 'DC01.corp.example')
        Marks = $marks; Machine = $machine; Account = $false; Fails = @{}; Asked = [System.Collections.Generic.List[string]]::new() }
    Set-HVRelease @{ 'ABC1232' = 'cleared' }
    Set-HVFitNotes -Images @{ '1' = 'AB'; '2' = 'AB' } -Versions @{ '2' = '12.2606.1003.205' }
}

# The notes of step 14: from which image each server was installed (two letters stand for its file and its SHA-256), and which version was
# chosen when it was registered, by the number of the server in the plan. $At: when the installs were noted.
function global:Set-HVFitNotes {
    param([System.Collections.IDictionary]$Images = @{}, [System.Collections.IDictionary]$Versions = @{}, [string]$At = '2026-12-17 11:40 UTC')
    $image = [ordered]@{}
    $version = [ordered]@{}
    foreach ($n in @($Images.Keys | Sort-Object)) {
        $image["$n"] = [ordered]@{ file = "azl-$("$($Images[$n])".ToLower()).iso"; bytes = [long]7516192768; sha256 = "$($Images[$n])" * 32; at = $At }
    }
    foreach ($n in @($Versions.Keys | Sort-Object)) { $version["$n"] = [ordered]@{ version = "$($Versions[$n])"; at = '2026-12-17 14:10 UTC' } }
    Save-ChapterTwoParameters -Sections ([ordered]@{ install = [ordered]@{ image = $image; version = $version } })
}

# What one side answers to a script. The read of the comparison is noted with the side that it tries to reach; no other script may run.
function global:Get-HVFitAnswer {
    param([string]$Side, [string]$Text, [object[]]$Arguments)
    if ($Text -ne "$script:JoinRead") { throw "test guard: a script that the stand-in does not know was sent to $Side" }
    $global:HVFit.Asked.Add("$Side to $($Arguments[0])")
    if ($global:HVFit.Fails[$Side]) { throw "$($global:HVFit.Fails[$Side])" }
    return $global:HVFit[$Side]
}

# The mocks of that world, after those of steps 13 and 14 and of task 18.1.
function global:Install-HVFitMocks {
    Install-HVServerMocks
    Install-HVNewSystemMocks -OldRead
    Install-HVGuardWorld
    Install-HVJoinMocks
    Mock Get-ChapterTwoClusterBase {
        @{ Name = 'AZL-OLD'; Nodes = @(1..3 | ForEach-Object { @{ Name = "OLD-N$_"; State = 'Up'; Serial = "ABC123$_" } }) }
    } -ParameterFilter { $Node -like 'OLD-*' }
    Mock Invoke-ChapterTwoOnServer { Get-HVFitAnswer -Side 'Node' -Text "$Script" -Arguments $Arguments }
    Mock Invoke-ChapterTwoOnNewServer {
        if ("$Script" -eq "$script:NewDrivesRead") { return $global:HVFit.Marks }
        if ("$Script" -eq "$script:NewSystemWho") { return (Get-HVNewAnswer -Server $Server -Text "$Script" -Arguments $Arguments) }
        return (Get-HVFitAnswer -Side 'Seen' -Text "$Script" -Arguments $Arguments)
    }
    Mock Test-ChapterTwoAzureWindow { $true }
    Mock Test-ChapterTwoAzureThere {
        if ($global:HVFit.Fails.Machine) { throw "$($global:HVFit.Fails.Machine)" }
        return [bool]$global:HVFit.Machine
    }
    Mock Get-ChapterTwoAzureJson { [pscustomobject]$global:HVFit.Machine }
    Mock Test-ChapterTwoComputerThere {
        if ($global:HVFit.Fails.Account) { throw "$($global:HVFit.Fails.Account)" }
        return [bool]$global:HVFit.Account
    }
}
