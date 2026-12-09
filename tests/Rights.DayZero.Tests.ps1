# The validation of the first day (S-DAY0-01 to S-DAY0-06): two questions are answered before the table. Do this server and the
# cluster fit together (the Windows of this server against the configuration versions of the cluster's VMs)? Does the
# signed-in account have the rights in the domain? A VM whose version this server does not run is a FAIL on the first day,
# not a finding of the later report. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    # The mocks of this file. HVRights holds what the stand-ins answer: Block (Get-MoveAccountBlock), Shares (the nodes
    # whose administrators' share does not open), Tools, Access (the rows of the cluster's access list; $null = it
    # cannot be read) and Proof (the proof in the record of the moves).
    function script:Install-RightsMocks {
        $global:HVRights = @{ Block = @{ Why = ''; Unread = '' }; Closed = @(); Tools = $false; Access = @(); Proof = $null }
        Mock Get-MoveAccountBlock { $global:HVRights.Block }
        Mock Test-NodeAdminShare { -not ($global:HVRights.Closed -contains (Get-HVShortName -Name $Fqdn)) }
        Mock Test-ClusterTools { [bool]$global:HVRights.Tools }
        Mock Get-ClusterAccessRows { if ($null -eq $global:HVRights.Access) { throw 'no access' }; @($global:HVRights.Access) }
        Mock Get-RightsRowSid { "$($Row.Sid)" }
        Mock Get-MoveTokenSids { @('S-1-5-21-11-22-33-513', 'S-1-5-21-11-22-33-1104', 'S-1-5-32-544') }
        Mock Read-MoveRecord { @{ State = $(if ($global:HVRights.Proof) { 'ok' } else { 'none' }); Proof = $global:HVRights.Proof; Moves = @() } }
    }
    function script:New-AccessRow {
        param([string]$Sid, [string]$Rights = 'Full', [string]$Type = 'Allow')
        return [pscustomobject]@{ Sid = $Sid; IdentityReference = "name of $Sid"; AccessControlType = $Type; ClusterRights = $Rights }
    }
    function script:Get-Row { param([object[]]$Rows, [string]$Key) return @($Rows | Where-Object { $_.Key -eq $Key })[0] }
    function script:Get-Cfg { return (New-HVCfg -Extra @{ ClusterName = 'AZL-OLD' }) }
    $script:Keys = @('Write', 'Grant', 'Versions', 'Os', 'Admin', 'Domain', 'Acted', 'Session', 'NodeAdmin', 'HyperV', 'Cluster', 'Path')
    $script:Other = 'Have a domain administrator at the console for phase 2: step 2.2a asks for the account there. ' +
        'Or let a domain administrator run the commands that phase 2 saves.'
}
AfterAll { $global:HVRights = $null; Restore-HVEnvironment }

Describe 'Day 0: do this server and the cluster fit together, and does the account have the rights in the domain' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Install-RightsMocks
        Add-HVCluster -W $global:HVWorld
        $script:Fit = '^{0} Do this server and the cluster fit together \(Windows and the versions of the VMs\)\? {1}\.$'
        $script:Domain = '^{0} Does the signed-in account have the rights in the domain that phase 2 needs\? {1}\.$'
    }

    It 'S-DAY0-01: every VM has a version this server runs: PASS, and both questions are answered YES before the table' {
        $null = Invoke-CheckRights -Cfg (Get-Cfg)
        (Get-HVLineMatch ($script:Fit -f 'OK', 'YES')).Count | Should -Be 1
        (Get-HVLineMatch ($script:Domain -f 'OK', 'YES')).Count | Should -Be 1
        $row = Get-Row @(Get-RightsRows -Cfg (Get-Cfg)) 'Versions'
        $row.Result | Should -Be 'PASS'
        $row.Found | Should -Be '6 VM(s), version(s) 9.0, 10.0; this server runs up to 10.0 (Hyper-V on this server says so)'
    }
    It 'S-DAY0-02: VMs with a version this server does not run: FAIL, the count and the version are named, and the answer is NO' {
        $global:HVWorld.NodeVMVersions = @{ 'azl-n1.corp.example' = @('11.2', '11.2', '10.0'); 'azl-n2.corp.example' = @('11.2') }
        $row = Get-Row @(Get-RightsRows -Cfg (Get-Cfg)) 'Versions'
        $row.Result | Should -Be 'FAIL'
        $row.Found | Should -Be '3 of 6 VM(s) have a version this server does not run (11.2); this server runs up to 10.0 (Hyper-V on this server says so)'
        $do = 'A version is never lowered, so these VMs cannot come to this server as it is, not even shut down. Before anything else, ' +
            'put a Windows Server on this server that runs version 11.2 *'
        $row.Do | Should -BeLike $do
        Clear-HVRun
        Invoke-CheckRights -Cfg (Get-Cfg) | Should -Be 1
        (Get-HVLineMatch ($script:Fit -f 'FAIL', 'NO')).Count | Should -Be 1
        (Get-HVLineMatch ($script:Domain -f 'OK', 'YES')).Count | Should -Be 1
    }
    It 'S-DAY0-03: <Label>: NOT KNOWN, never a PASS, and the answer is NOT KNOWN' -ForEach @(
        @{ Label = 'a node could not be read'; Nodes = @{ 'azl-n2.corp.example' = 'throw' }; HostVersions = $null
            Found = 'the VMs of AZL-N2 could not be read; *' }
        @{ Label = 'the versions this server runs are not known'; Nodes = $null; HostVersions = @{ Versions = @(); How = '' }
            Found = 'the versions this server runs are not known for its Windows' }
    ) {
        $global:HVWorld.NodeVMVersions = $Nodes
        $global:HVWorld.HostVMVersions = $HostVersions
        $row = Get-Row @(Get-RightsRows -Cfg (Get-Cfg)) 'Versions'
        $row.Result | Should -Be 'NOT KNOWN'
        $row.Found | Should -BeLike $Found
        Clear-HVRun
        $null = Invoke-CheckRights -Cfg (Get-Cfg)
        (Get-HVLineMatch ($script:Fit -f 'WARN', 'NOT KNOWN')).Count | Should -Be 1
    }
    It 'S-DAY0-03: a VM with a version this server does not run is a FAIL also when another node could not be read' {
        $global:HVWorld.NodeVMVersions = @{ 'azl-n1.corp.example' = @('12.0'); 'azl-n2.corp.example' = 'throw' }
        (Get-Row @(Get-RightsRows -Cfg (Get-Cfg)) 'Versions').Result | Should -Be 'FAIL'
    }
    It 'S-DAY0-04: a Windows older than the wizard is made for is a FAIL of its own row, and the answer is NO' {
        $global:HVWorld.HostBuild = 17763
        $row = Get-Row @(Get-RightsRows -Cfg (Get-Cfg)) 'Os'
        $row.Result | Should -Be 'FAIL'
        $row.Found | Should -Be 'build 17763 is older than Windows Server 2022 (build 20348)'
        Clear-HVRun
        $null = Invoke-CheckRights -Cfg (Get-Cfg)
        (Get-HVLineMatch ($script:Fit -f 'FAIL', 'NO')).Count | Should -Be 1
    }
    It 'S-DAY0-05: the account may not write in the domain: the answer is NO; the right that cannot be read alone gives NOT KNOWN' {
        $global:HVWorld.NoWrite = @{ '' = '*' }
        $null = Invoke-CheckRights -Cfg (Get-Cfg)
        (Get-HVLineMatch ($script:Domain -f 'FAIL', 'NO')).Count | Should -Be 1
        Clear-HVRun
        $global:HVWorld.NoWrite = $null
        $global:HVWorld.WriterAdmin = 'no'
        $null = Invoke-CheckRights -Cfg (Get-Cfg)
        (Get-HVLineMatch ($script:Domain -f 'WARN', 'NOT KNOWN')).Count | Should -Be 1
    }
    It 'S-DAY0-07: only an account that phase 2 still changes is tested: one that is done and cannot be written is no FAIL' {
        Set-HVDefaultAnswer 'yes'
        $global:HVWorld.AdFail = 'AZL-N2'
        Invoke-HVLinkRun | Should -Be 3
        $global:HVWorld.AdFail = ''
        $global:HVWorld.NoWrite = @{ '' = @('HV-NODE-01', 'AZL-N1') }
        $row = Get-Row @(Get-RightsRows -Cfg (Get-Cfg)) 'Write'
        $row.Result | Should -Be 'PASS'
        $row.Found | Should -Be 'on every account that phase 2 still changes: AZL-N2, AZL-N3'
        $global:HVWorld.NoWrite = @{ '' = @('AZL-N3') }
        (Get-Row @(Get-RightsRows -Cfg (Get-Cfg)) 'Write').Found | Should -Be 'Active Directory does not let it change: AZL-N3'
    }
    It 'S-DAY0-07: the day-0 row and step 2.2a use one test: they name the same accounts' {
        $global:HVWorld.NoWrite = @{ '' = @('AZL-N1', 'AZL-N3') }
        $link = Get-ClusterLink -Cfg (Get-Cfg) -Running $true
        $gaps = Get-LinkWriteGaps -Ctx @{ Link = $link; Writer = $null }
        (Get-Row @(Get-RightsRows -Cfg (Get-Cfg)) 'Write').Found | Should -Be "Active Directory does not let it change: $($gaps.Refused -join ', ')"
    }
    It 'S-DAY0-07: a node that could not be asked gets nothing written yet: what it will need is NOT KNOWN, never a PASS' {
        Set-HVNodeUnasked -W $global:HVWorld -Node 'AZL-N2' -Kind 'Port'
        $row = Get-Row @(Get-RightsRows -Cfg (Get-Cfg)) 'Write'
        $row.Result | Should -Be 'NOT KNOWN'
        $row.Found | Should -Be 'what is written for AZL-N2 is not known until it answers'
    }
    It 'S-DAY0-06: the two answers come before the table' {
        $null = Invoke-CheckRights -Cfg (Get-Cfg)
        $text = @($global:HVConsole | ForEach-Object { "$_" })
        $answer = [array]::FindIndex([string[]]$text, [Predicate[string]] { param($l) $l -like '*Do this server and the cluster fit together*' })
        $table = [array]::FindIndex([string[]]$text, [Predicate[string]] { param($l) $l -like '==== EVERY ROW, FOR EVERY PHASE*' })
        $answer | Should -BeGreaterThan -1
        $table | Should -BeGreaterThan $answer
    }
}

Describe 'Day 0: the versions a server runs' {
    BeforeAll { Reset-HV }

    It 'the highest of a list of versions is found by number, not by text' {
        Get-HighestVersion -Versions '9.0', '10.0', '8.3' | Should -Be '10.0'
        Get-HighestVersion -Versions '11.2', '11.10', '9.3' | Should -Be '11.10'
        Get-HighestVersion -Versions @() | Should -Be ''
    }
    It 'without Hyper-V on this server the versions are taken from the build of Windows; a build that was never read is not guessed' {
        Mock Get-VMHostSupportedVersion { throw 'no Hyper-V here' }
        Mock Get-HostBuild { 20348 }
        $here = Get-HostVMVersions
        Get-HighestVersion -Versions $here.Versions | Should -Be '10.0'
        $here.How | Should -Be 'by the build of its Windows (20348)'
        Mock Get-HostBuild { 26100 }
        Get-HighestVersion -Versions (Get-HostVMVersions).Versions | Should -Be '12.0'
        @((Get-HostVMVersions).Versions) -contains '11.2' | Should -BeTrue
        Mock Get-HostBuild { 99999 }
        @((Get-HostVMVersions).Versions).Count | Should -Be 0
    }
}
