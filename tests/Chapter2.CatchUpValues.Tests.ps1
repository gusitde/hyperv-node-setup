# The catch-up (letter C of the first page), the values that it writes: the servers of the plan next to those that are there (S-CATCH-20),
# the unit, the networks and the place in Azure (S-CATCH-21), the note of the old cluster (S-CATCH-22), and the guard of steps 13 and 14
# that goes by them (S-CATCH-11, 23). Whole runs are in Chapter2.CatchUp.Tests.ps1. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    # A cluster as task CU.2 reads it: its servers as 'name tag address', and everything else that a test wants to say of it.
    function script:New-CuCluster {
        param([string[]]$Servers = @('REAL-01 ABC1231 10.10.50.81'), [hashtable]$With = @{})
        $new = @{ Name = 'AZL-REAL'; Node = 'REAL-01'; Place = 'OU=AZL-REAL,OU=Clusters,DC=corp,DC=example'; Address = @{}; Network = $null; Azure = $null
            System = @{ Version = '12.2611.1004.13'; Switchless = '' }; More = @{ Address = ''; Witness = ''; TimeType = 'NT5DS'; TimeList = '' }
            Problems = @{}; Base = @{ Domain = 'corp.example'; Nodes = @() } }
        foreach ($text in $Servers) {
            $part = $text -split ' '
            $new.Base.Nodes += @{ Name = $part[0]; Serial = $part[1]; State = 'Up' }
            $new.Address[$part[0]] = $part[2]
        }
        foreach ($key in $With.Keys) { $new[$key] = $With[$key] }
        return $new
    }
    # The servers of the file after the catch-up, each as 'order name tag address'.
    function script:Get-CuServers {
        param([string[]]$Servers)
        return @(Get-CatchUpServers -File (Read-ChapterTwoParameters) -New (New-CuCluster -Servers $Servers) |
                ForEach-Object { "$($_.order) $($_.name) $($_.serviceTag) $($_.address)".Trim() })
    }
    # The sections as text, to compare them.
    function script:Get-CuNet { param($New) return (Get-CatchUpNetworkSection -File (Read-ChapterTwoParameters) -New $New) }
}
AfterAll {
    $names = 'HVWho', 'HVJoin', 'HVAcross', 'HVCatchUp', 'HVGuard', 'HVServers', 'HVServerReads', 'HVIdrac', 'HVInstall', 'HVNew'
    Remove-Variable -Name $names -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'The values that the catch-up writes' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Set-HVPlanFile -Servers 3
    }

    # Given a cluster of one server that the plan knows by its service tag under another name, one that it knows by its name only, one
    # that it does not know, and one of two servers; When the servers are put together; Then the real ones come first with their real
    # values, a planned server that joins later stays, and an unknown server takes the place of the planned first one; So that no server
    # stands in the plan twice, and none that is to join is lost; As measured by the list.
    It 'S-CATCH-20: the real servers come first with their real values, and those that join later stay as planned' {
        $later = @('AZN-02 ABC1232 10.10.50.12', 'AZN-03 ABC1233 10.10.50.13')
        Get-CuServers 'REAL-01 ABC1231 10.10.50.81' | Should -Be @('1 REAL-01 ABC1231 10.10.50.81', "2 $($later[0])", "3 $($later[1])")
        Get-CuServers 'AZN-01  ' | Should -Be @('1 AZN-01 ABC1231 10.10.50.11', "2 $($later[0])", "3 $($later[1])")
        Get-CuServers 'OTHER-1 XYZ0001 10.10.50.90' | Should -Be @('1 OTHER-1 XYZ0001 10.10.50.90', "2 $($later[0])", "3 $($later[1])")
        Get-CuServers 'REAL-01 ABC1231 10.10.50.81', 'REAL-02 ABC1232 ' |
            Should -Be @('1 REAL-01 ABC1231 10.10.50.81', '2 REAL-02 ABC1232 10.10.50.12', "3 $($later[1])")
    }

    # Given a cluster that is noted as formed, and that a server has joined since; When the catch-up runs again; Then the count of the
    # servers at the start stays what it was, and a server that nobody planned is added and takes nobody's place; So that a later run
    # does not rewrite the past; As measured by the counts and the names.
    It 'S-CATCH-20: a later run keeps the count at the start, and adds a server that nobody planned' {
        Save-ChapterTwoParameters -Sections ([ordered]@{ formed = [ordered]@{ cluster = 'AZL-REAL'; at = '2026-12-23 10:00 UTC'; by = 'the catch-up' } })
        $file = Read-ChapterTwoParameters
        $new = New-CuCluster -Servers 'AZN-01 ABC1231 10.10.50.11', 'AZN-02 ABC1232 10.10.50.12', 'OTHER-1 XYZ0001 10.10.50.90'
        (Get-CatchUpClusterSection -File $file -New $new).serversAtStart | Should -Be 1
        @(Get-CatchUpServers -File $file -New $new | ForEach-Object { $_.name }) | Should -Be @('AZN-01', 'AZN-02', 'OTHER-1', 'AZN-03')
        $seen = @{ New = $new; Old = @{ None = $true } }
        $out = Get-CatchUpSections -Seen $seen -File $file
        $out.cluster.serversInTheEnd | Should -Be 4
        $out.Contains('formed') | Should -BeFalse -Because 'the note of the first run stays'
        @(Get-CatchUpServers -File $file -New (New-CuCluster -Servers 'OTHER-1 XYZ0001 10.10.50.90') | ForEach-Object { $_.name }) |
            Should -Be @('OTHER-1', 'AZN-01', 'AZN-02', 'AZN-03') -Because 'only the first run gives the place of a planned server away'
    }

    # Given the places of three clusters in the directory; When the unit is taken from them; Then an escaped comma belongs to the name, and
    # a container that is no unit gives none; So that no wrong unit is written; As measured by the name and the place.
    It 'S-CATCH-21: the unit is read from the place of the cluster, and a container is no unit' {
        $of = { param($path) $u = Get-CatchUpUnit -Path $path; "$($u.Name)|$($u.Place)" }
        & $of 'OU=AZL-REAL,OU=Clusters,DC=corp,DC=example' | Should -Be 'AZL-REAL|OU=Clusters,DC=corp,DC=example'
        & $of 'OU=Lab\, new,DC=corp,DC=example' | Should -Be 'Lab, new|DC=corp,DC=example'
        & $of 'CN=Computers,DC=corp,DC=example' | Should -Be '|'
        & $of '' | Should -Be '|'
    }

    # Given a cluster of one server without a storage network, and one with two VLANs through switches; its time from the domain, or from a
    # list; its own address inside or outside the planned range, or not read; When the networks are put together; Then a value that was not
    # read leaves the planned one, and only a range that cannot be right goes; So that the file holds no guess; As measured by the section.
    It 'S-CATCH-21: a value that was not read leaves the planned one, and only a range that cannot be right goes' {
        $was = (Read-ChapterTwoParameters).network
        $plain = Get-CuNet (New-CuCluster)
        "$($plain.gateway) $($plain.prefixLength) $($plain.dnsServers) $($plain.storageVlans) $($plain.timeServers) $($plain.servicesFirst)" |
            Should -Be "$($was.gateway) $($was.prefixLength) $($was.dnsServers) $($was.storageVlans) $($was.timeServers) $($was.servicesFirst)"
        $one = Get-CuNet (New-CuCluster -With @{ Network = @{ Intents = @(@{ Storage = $true; Vlans = @('811') }) } })
        "$($one.storageVlans)" | Should -Be "$($was.storageVlans)" -Because 'one VLAN is not the two that the parameters want'
        $net = @{ Gateway = '10.10.50.1'; Prefix = 25; Dns = @('10.10.50.5', ''); Intents = @(@{ Storage = $true; Vlans = @('811', '812') }) }
        $more = @{ Address = '10.10.50.65'; Witness = ''; TimeType = 'NTP'; TimeList = 'a.example,0x8  b.example a.example,0x9' }
        $full = Get-CuNet (New-CuCluster -With @{ Network = $net; More = $more; System = @{ Version = '12'; Switchless = 'False' } })
        "$($full.gateway) $($full.prefixLength) $($full.dnsServers) $($full.storageVlans -join '/') $($full.storageThroughSwitches)" |
            Should -Be '10.10.50.1 25 10.10.50.5 811/812 True'
        $full.timeServers -join ' ' | Should -Be 'a.example b.example'
        $full.servicesFirst | Should -Be '10.10.50.60' -Because 'the last address of the range is the one of the cluster'
        foreach ($address in '10.10.50.59', '10.10.50.66') {
            $more.Address = $address
            $out = Get-CuNet (New-CuCluster -With @{ More = $more })
            "$($out.Contains('servicesFirst')) $($out.Contains('servicesLast'))" | Should -Be 'False False' -Because "$address lies outside it"
        }
    }

    # Given another subscription and region than the plan has, the same ones, and a part of Azure that was not read; When the place in Azure
    # is put together; Then the name of the subscription goes with its id, the words of the region with the region, and nothing changes
    # when nothing was read; So that no name stands next to a foreign id; As measured by the section.
    It 'S-CATCH-21: the name of a subscription and the words of a region go when their value is another one' {
        $file = Read-ChapterTwoParameters
        $was = $file.azure
        $of = {
            param($azure)
            $a = Get-CatchUpAzureSection -File $file -New (New-CuCluster -With @{ Azure = $azure })
            "$($a.subscriptionName)|$($a.regionText)|$($a.region)"
        }
        $planned = "$($was.subscriptionName)|$($was.regionText)|$($was.region)"
        & $of @{ Subscription = "$($was.subscriptionId)"; ResourceGroup = 'rg-azl-real'; Location = "$($was.region)" } | Should -Be $planned
        $other = @{ Tenant = ''; Subscription = '00000000-0000-0000-0000-0000000000ff'; ResourceGroup = 'rg'; Location = 'westeurope' }
        & $of $other | Should -Be '|westeurope|westeurope'
        & $of $null | Should -Be $planned
        $was | Add-Member -NotePropertyName resourceGroupIsNew -NotePropertyValue $true -Force
        $there = Get-CatchUpAzureSection -File $file -New (New-CuCluster -With @{ Azure = $other })
        $there.resourceGroupIsNew | Should -BeFalse -Because 'a cluster stands in that group: step 8 is not to make it'
    }

    # Given an old cluster that answers through another server than the file names, one that is only guessed, and none any more; When the
    # note of it is put together; Then the server that answers takes the place of the freed one, a guess is not written, and the note is
    # emptied when there is no old cluster any more; So that step 7 and step 11 reach a server that is there; As measured by the note.
    It 'S-CATCH-22: the note of the old cluster names a server that answers, and is emptied when there is no old cluster any more' {
        $of = { param($file, $old) $s = Get-CatchUpOldSection -File $file -Old $old; if ($s) { "$($s.name)/$($s.node)" } else { 'stays' } }
        $file = { param($name, $node) [pscustomobject]@{ oldCluster = [pscustomobject]@{ name = $name; node = $node } } }
        $nodes = @(@{ Name = 'AZL-N1'; State = 'Up' }, @{ Name = 'AZL-N2'; State = 'Down' })
        $old = @{ None = $false; Sure = $true; Name = 'AZL-OLD'; Cluster = @{ Nodes = $nodes }; Inside = @{ Door = 'AZL-N1' } }
        & $of (& $file 'AZL-OLD' 'AZL-N2.corp.example') $old | Should -Be 'AZL-OLD/AZL-N1'
        & $of (& $file 'AZL-OLD' 'azl-n1.corp.example') $old | Should -Be 'stays'
        & $of (& $file '' '') $old | Should -Be 'AZL-OLD/AZL-N1'
        & $of (& $file 'AZL-OLD' 'AZL-N2') @{ None = $true } | Should -Be '/'
        & $of (& $file '' '') @{ None = $true } | Should -Be 'stays'
        & $of (& $file 'AZL-OLD' 'AZL-N2') @{ None = $false; Sure = $false; Name = 'TYPED' } | Should -Be 'stays'
    }
}

Describe 'The guard of steps 13 and 14 after the catch-up' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVGuard
        Set-HVGuardServer -Number 2
        Install-HVServerMocks
        Install-HVGuardWorld
        [System.IO.File]::Delete((Get-ChapterTwoDrainRecordPath))
        Save-ChapterTwoParameters -Sections ([ordered]@{ oldCluster = [ordered]@{ name = 'AZL-OLD'; node = 'OLD-N1' } })
        function script:Set-GuardNoted {
            Save-ChapterTwoParameters -Sections ([ordered]@{ formed = [ordered]@{ cluster = 'AZL-NEW'; at = '2026-12-23 10:00 UTC'; by = 'the catch-up' } })
        }
        function script:Get-GuardSays { param([int]$Number) return (Get-ServerGuard -Tag "ABC123$Number" -Name "AZN-0$Number").Stop }
    }

    # Given a cluster that the catch-up noted as formed, with the service tag of its server; When step 13 or 14 is asked for that server;
    # Then the guard refuses it, says that the catch-up read the cluster, and asks neither Azure nor the directory; So that no server that
    # carries the new cluster is erased; As measured by the words and the questions to the directory.
    It 'S-CATCH-11: a server of the cluster that the catch-up read is refused' {
        Set-GuardNoted
        Get-GuardSays 1 | Should -Match 'AZN-01 \(service tag ABC1231\) is .* of the new cluster AZL-NEW'
        "$(Get-GuardFormedWhy -Place (Get-FormPlace))" | Should -Be 'the catch-up read it as formed, 2026-12-23 10:00 UTC'
        $global:HVGuard.Asks | Should -Be 0
    }

    # Given an old cluster that only the parameters name, because its server was emptied by hand and step 11 never ran; When the guard is
    # asked for another server of it, before and after the new cluster is formed, while the old one answers, while it does not, and after
    # the catch-up was told that it is gone; Then the server is refused from the formation on until the old cluster is gone; So that a
    # server that still carries VMs is never erased; As measured by the words.
    It 'S-CATCH-23: the old cluster that the parameters name counts from the formation on, also without a record of step 11' {
        $global:HVGuard.There = $false
        Get-GuardSays 2 | Should -Be ''
        Set-GuardNoted
        Get-GuardSays 2 | Should -Match 'is the node OLD-N2 of the old cluster AZL-OLD, and has no release\. This version releases no server'
        foreach ($name in 'OLD-N1', 'OLD-N2', 'OLD-N3') { $global:HVGuard.Nodes[$name].On = $false }
        Get-GuardSays 2 | Should -Match 'which could not be read now .* Once it is gone for good, say so in the catch-up \(letter C on the first page\)'
        Save-ChapterTwoParameters -Sections ([ordered]@{ oldCluster = [ordered]@{ name = ''; node = '' } })
        Get-GuardSays 2 | Should -Be ''
    }
}
