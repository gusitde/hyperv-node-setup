# Helpers of the tests of task 9.3, check the values (Chapter2.ParametersCheck.Tests.ps1, Chapter2.ParametersCheckNet.Tests.ps1):
# the parameters file as tasks 7.2 and 9.2 leave it, and the stand-in of what is there today: computer accounts, DNS records,
# addresses that answer (the gateway does), the paths of the directory, the names that Azure has taken, DNS servers that know the
# domain, iDRACs that answer; this server stands in the network of the new cluster. Names start with HVChk. Fictional names only. ASCII only.

$global:HVChkPlace = 'OU=Servers,DC=corp,DC=example'

# The parameters file as tasks 7.2 and 9.2 leave it: a cluster of two servers (or one), with or without an image.
function global:Set-HVChkFile {
    param([int]$Servers = 2, [string]$Image = '', [string]$Deploy = 'azl-new-deploy', [string[]]$Time = @('dc01.corp.example', 'dc02.corp.example'))
    Set-HVGiveFile
    $cluster = [ordered]@{ name = 'AZL-NEW'; serversAtStart = 1; serversInTheEnd = $Servers; domain = 'corp.example'; unit = 'AZL-NEW'
        unitPath = "OU=AZL-NEW,$($global:HVChkPlace)"; deploymentAccount = $Deploy; vault = 'azl-new-kv'; witness = 'azlnewwitness'
        installImage = $Image; timeZone = 'W. Europe Standard Time' }
    if ($Servers -lt 2) { $cluster.witness = '' }
    $list = @(1..$Servers | ForEach-Object {
            [ordered]@{ order = $_; name = "AZN-0$_"; serviceTag = "ABC123$_"; idrac = "10.10.60.1$_"; address = "10.10.50.1$_" }
        })
    $network = [ordered]@{ gateway = '10.10.50.1'; prefixLength = 24; dnsServers = @('10.10.50.2', '10.10.50.3'); servicesFirst = '10.10.50.60'
        servicesLast = '10.10.50.65' }
    if ($Servers -ge 2) { $network.storageThroughSwitches = $true; $network.storageVlans = @(711, 712) }
    if ($Time.Count -gt 0) { $network.timeServers = @($Time) }
    Save-ChapterTwoParameters -Sections ([ordered]@{ cluster = $cluster; servers = $list; network = $network })
}
# What is there today: nothing is taken, nothing answers, the place of the unit is there, the window is signed in.
function global:Set-HVChkWorld {
    $global:HVPlan = @{ Computers = @(); Dns = @{}; Answers = @{ '10.10.50.1' = 'a ping' }; Paths = @($global:HVChkPlace); Azure = @{}; Window = $true
        Down = ''; Silent = @(); DnsDomain = @{}; IdracShut = @(); Far = @() }
}
# The directory of the world: its computer accounts and its paths.
function global:Install-HVChkDirectoryMocks {
    Mock Test-ChapterTwoComputerThere {
        if ($global:HVPlan.Down -eq 'directory') { throw 'The server is not operational' }
        $global:HVPlan.Computers -contains $Name
    }
    Mock Test-ChapterTwoDirectoryPath {
        if ($global:HVPlan.Down -eq 'directory') { throw 'The server is not operational' }
        $global:HVPlan.Paths -contains $Path
    }
}
# -RealDirectory: the directory is read by the wizard's own reads, on the stand-ins of its commands (Extra.Who.ps1).
function global:Install-HVChkMocks {
    param([object[]]$Tools, [switch]$RealDirectory)
    Mock Get-ChapterTwoToolState { @($Tools | ForEach-Object { @{ Tool = $_; State = 'there'; Text = 'there' } }) }
    if (-not $RealDirectory) { Install-HVChkDirectoryMocks }
    Mock Get-ChapterTwoDnsRecords {
        if ($global:HVPlan.Down -eq 'dns') { throw 'This operation returned because the timeout period expired' }
        @($global:HVPlan.Dns[$Name] | Where-Object { $_ })
    }
    Mock Get-ChapterTwoAddressAnswer { "$($global:HVPlan.Answers[$Address])" }
    Mock Get-ChapterTwoTimeSilence { if ($global:HVPlan.Silent -contains $Server) { 'error: 0x800705B4' } else { '' } }
    Install-HVChkNetMocks
    Mock Test-ChapterTwoAzureWindow { [bool]$global:HVPlan.Window }
    Mock Get-ChapterTwoAzureNameState {
        if ($global:HVPlan.Down -eq 'azure') { throw 'Azure answered 503 to a question about checkNameAvailability' }
        if ($global:HVPlan.Azure[$Name]) { return "$($global:HVPlan.Azure[$Name])" }
        return 'free'
    }
    Mock Get-ChapterTwoStorageFacts { @{ Keys = $true; Closed = '' } }
}
function global:Invoke-HVChkRun { return (Invoke-HVEntryRun -Key 9 -Ids '9.3') }
function global:Get-HVChkText { return (($global:HVLines -join ' ') -replace '\s+', ' ') }

# The DNS servers of the plan, which know the domain unless the world says otherwise ('unknown', or 'silent' for no answer),
# the iDRACs, which answer unless their address and port stand in IdracShut, and the addresses of another network (Far).
function global:Install-HVChkNetMocks {
    Mock Test-ChapterTwoOnNetwork { $global:HVPlan.Far -notcontains $Address }
    Mock Get-ChapterTwoDnsDomainState {
        $said = "$($global:HVPlan.DnsDomain[$Server])"
        if ($global:HVPlan.Down -eq 'dns' -or $said -eq 'silent') { throw 'This operation returned because the timeout period expired' }
        if ($said) { return $said }
        return 'knows'
    }
    Mock Test-TcpPort { $global:HVPlan.IdracShut -notcontains "$($ComputerName):$Port" }
}
