# What the rest of the wizard says when this server and the cluster run two editions of Windows (S-COPYLINK-5 to S-COPYLINK-8): the
# readiness rows, the cluster that step 5 asks for itself, the rights of step 2 in "Check the rights", and step 2 itself. VMs move by
# copy between such a pair, so the delegation of step 2 is not needed for them. One case per scenario, named after its id: Given is the
# set-up, When the action, Then and As measured by the assertions. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:NoLink = 'constrained delegation is not needed: VMs move by copy between this server and the cluster (two editions of Windows)'
    $script:LinkLine = '^INFO This server and the cluster run two editions of Windows \(Windows Server and Azure Local\): VMs move between ' +
        'them by copy, and step 2 is not needed for that\. Step 2 is only needed where Hyper-V moves VMs directly; it can still be run\.$'
    # The pair: no delegation in either direction, this server Windows Server (79), every node Azure Local (406).
    function script:Set-Pair {
        foreach ($account in @($global:HVWorld.AD.Values)) { $account.Targets = @(); $account.Uac = [int64]4096 }
        Set-HVTwoEditions -W $global:HVWorld
    }
    # The world of step 2 and of the check of rights: Hyper-V runs, the cluster is there, nothing of the link is written yet.
    function script:Initialize-LinkWorld {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
    }
    # The stand-ins of the check of rights for what it reads beyond Active Directory (as in Rights.Check.Tests.ps1): every right there.
    function script:Install-PairRightsMocks {
        Mock Get-MoveAccountBlock { @{ Why = ''; Unread = '' } }
        Mock Test-NodeAdminShare { $true }
        Mock Test-ClusterTools { $true }
        Mock Get-ClusterAccessRows {
            @([pscustomobject]@{ Sid = 'S-1-5-32-544'; IdentityReference = 'admins'; AccessControlType = 'Allow'; ClusterRights = 'Full' })
        }
        Mock Get-RightsRowSid { "$($Row.Sid)" }
        Mock Get-MoveTokenSids { @('S-1-5-21-11-22-33-513', 'S-1-5-21-11-22-33-1104', 'S-1-5-32-544') }
        Mock Read-MoveRecord { @{ State = 'ok'; Proof = @{ at = '2026-12-09 10:55'; by = 'CORP\hvadmin'; cluster = 'AZL-OLD' }; Moves = @() } }
    }
    function script:Get-Row { param([object[]]$Rows, [string]$Name) return @($Rows | Where-Object { "$($_.Check)$($_.Key)" -eq $Name })[0] }
}
AfterAll { Restore-HVEnvironment }

Describe 'The wizard around step 5 between Windows Server and Azure Local' {
    It 'S-COPYLINK-5: check 10 and the node rows say the delegation is not needed; what a copy needs stays a need' {
        Initialize-HVMoveTest
        Set-Pair
        $W = $global:HVWorld
        $W.Nodes['azl-n3.corp.example'].Host.VirtualMachineMigrationEnabled = $false
        $W.Nodes['azl-n3.corp.example'].Host.VirtualMachineMigrationAuthenticationType = 'CredSSP'
        $W.Ports['azl-n2.corp.example:445'] = $false
        $W.Nodes['azl-n1.corp.example'].Switches = @('OtherSwitch')
        $cfg = New-HVP5Cfg
        $rows = @(Get-ReadinessReport $cfg)
        (Get-Row $rows 'Sign-in').Result | Should -Be 'PASS'
        (Get-Row $rows 'Sign-in').Detail | Should -Be "Kerberos; $script:NoLink"
        @($rows | Where-Object { "$($_.Check)" -like 'Node *' -and $_.Result -eq 'FAIL' }).Count | Should -Be 0
        (Get-Row $rows 'Node AZL-N1').Result | Should -Be 'WARN'
        (Get-Row $rows 'Node AZL-N1').Detail | Should -Be "no switch named 'ExtSwitch' there; $script:NoLink"
        (Get-Row $rows 'Node AZL-N2').Result | Should -Be 'WARN'
        (Get-Row $rows 'Node AZL-N2').Detail | Should -Be "TCP 445 does not answer from this host (a move by copy needs it); $script:NoLink"
        (Get-Row $rows 'Node AZL-N3').Result | Should -Be 'PASS'
        (Get-Row $rows 'Node AZL-N3').Detail | Should -Be "up, TCP 445 open, switch and version $($cfg.TargetVersion) present; $script:NoLink"
        Clear-HVRun
        $run = New-MoveRun -Cfg $cfg
        Test-MovePhaseGates -Run $run | Should -BeNullOrEmpty
        Test-MoveTestReady -Cfg $cfg | Should -BeNullOrEmpty
        (Get-HVLineMatch "^INFO Readiness row '(Sign-in|Node [^']+)' says FAIL").Count | Should -Be 0
    }

    It 'S-COPYLINK-6: no cluster named: step 5 asks for it and keeps it; when nobody can answer, a FAIL that does not send to step 2' {
        Initialize-HVMoveTest
        Set-Pair
        $cfg = New-HVCfgAsked -Extra @{ MigrationNetwork = '10.10.50.0/24'; DriveLetter = 'V' }
        Set-HVAnswers @('AZL-OLD', '4')
        Get-HVExit (Invoke-PhaseMove -Cfg $cfg) | Should -Be 2
        $cfg.ClusterName | Should -Be 'AZL-OLD'
        (Get-HVLineMatch '^OK Cluster AZL-OLD \(azl-old\.corp\.example\): 3 node\(s\)').Count | Should -Be 1
        (Get-HVLineMatch '^FAIL ').Count | Should -Be 0
        (Get-HVLineMatch 'step 2 links this server with the cluster first').Count | Should -Be 0
        $saved = Get-Content -Raw -LiteralPath (Join-Path (Get-HVFolder) 'HyperV-Node.answers.json') | ConvertFrom-Json
        $saved.ClusterName | Should -Be 'AZL-OLD'
        Clear-HVRun
        Set-HVCanAsk $false
        $quiet = New-HVCfgAsked -Extra @{ MigrationNetwork = '10.10.50.0/24'; DriveLetter = 'V' }
        Get-HVExit (Invoke-PhaseMove -Cfg $quiet) | Should -Be 1
        (Get-HVLineMatch (Get-HVP5GatePattern -N 4)).Count | Should -Be 1
        (Get-HVLineMatch '^FAIL .*step 2').Count | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 0
    }

    It 'S-COPYLINK-7: the two rights of step 2 are NOT NEEDED: no FAIL, no right claimed, and the count says so' {
        Initialize-LinkWorld
        Install-PairRightsMocks
        Set-HVTwoEditions -W $global:HVWorld
        $global:HVWorld.NoWrite = @{ '' = @('AZL-N1', 'AZL-N3') }
        $global:HVWorld.WriterAdmin = 'no'
        $cfg = New-HVCfg -Extra @{ ClusterName = 'AZL-OLD' }
        $rows = @(Get-RightsRows -Cfg $cfg)
        foreach ($key in 'Write', 'Grant') {
            (Get-Row $rows $key).Result | Should -Be 'NOT NEEDED'
            (Get-Row $rows $key).Found | Should -Be "$script:NoLink, so this right is not needed"
            (Get-Row $rows $key).Do | Should -BeNullOrEmpty
        }
        @($rows | Where-Object { $_.Result -eq 'FAIL' }).Count | Should -Be 0
        Clear-HVRun
        Invoke-CheckRights -Cfg $cfg | Should -Be 0
        (Get-HVLineMatch '^INFO Does the signed-in account have the rights in the domain that step 2 needs\? NOT NEEDED\.$').Count | Should -Be 1
        (Get-HVLineMatch '^INFO .+ \(step 2\): NOT NEEDED\. Constrained delegation is not needed: VMs move by copy').Count | Should -Be 2
        (Get-HVLineMatch '^OK Every row that is needed was tested and is a PASS: 10 of 12\. Not needed: 2\.$').Count | Should -Be 1
        (Get-HVLineMatch '^(FAIL|WARN) ').Count | Should -Be 0
    }

    It 'S-COPYLINK-8: step 2 says once that it is not needed for moves between these two, and it still runs as it is' {
        Initialize-LinkWorld
        Set-HVTwoEditions -W $global:HVWorld
        Set-HVDefaultAnswer 'yes'
        Invoke-HVLinkRun | Should -Be 0
        (Get-HVLineMatch $script:LinkLine).Count | Should -Be 1
        @($global:HVAdCalls).Count | Should -BeGreaterThan 0
        Initialize-LinkWorld
        Set-HVDefaultAnswer 'yes'
        Invoke-HVLinkRun | Should -Be 0
        (Get-HVLineMatch 'two editions of Windows').Count | Should -Be 0
    }
}
