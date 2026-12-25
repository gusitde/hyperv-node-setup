# The catch-up (letter C): the rows of the list of what is left, their order, and the advice that the lines give. Each test says what must
# hold. The world is Helpers/Extra.CatchUp.ps1. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
}
AfterAll {
    Remove-Variable -Name HVWho, HVJoin, HVAcross, HVCatchUp -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'The catch-up: list of what is left, and its advice' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVCatchUp
        Install-HVCatchUpMocks
    }

    # Given that the service tags of the old cluster could not be read, while the plan has a name and an address for its servers; Then the
    # list does not say that the plan has none, and no server stands in it twice.
    It 'S-CATCH-35: tags that were not read are not called a hole in the plan, and no server stands in the list twice' {
        $global:HVCatchUp.OldFails = 'x'
        $null = Invoke-HVCatchUp
        $join = @(Get-HVCatchUpPieces | Where-Object { $_ -match ' joins ' }) -join ' // '
        $join | Should -Not -Match 'the plan has no name and no address for it'
        @(Get-HVCatchUpPieces | Where-Object { $_ -match ' joins ' }).Count | Should -Be 2
    }

    # Given that nobody could read which system the new cluster runs; Then the list does not say of steps 12 to 15 that they are done with
    # a version that is missing.
    It 'S-CATCH-36: a cluster whose system could not be read is not called built in the list' {
        $global:HVJoin.Fails['System'] = 'Access is denied.'
        $null = Invoke-HVCatchUp -Answers @('1', '')
        @(Get-HVCatchUpPieces)[0] | Should -Not -Match '\| done \|'
    }

    # Given the server that step 11 paused, still up and paused; Then its state is explained as step 11 left it, and the line does not say
    # that its VMs are missing from the list, for they were read.
    It 'S-CATCH-37: a server that step 11 paused is explained, and its VMs that were read are not called missing' {
        $global:HVAcross.Clusters['AZL-OLD'].Nodes[1].State = 'Paused'
        $global:HVCatchUp.Old['AZL-N2'] = 'ABC1233'
        $global:HVAcross.Rows = @($global:HVAcross.Rows) + @(New-HVAcrossRow -Name 'PAYROLL-01' -Id '77777777-7777-4777-8777-777777777777' -On 'AZL-N2')
        $null = Invoke-HVCatchUp
        Get-HVCatchUpSaid 'K-2' | Should -Match '3 VM\(s\)' -Because 'the VM of the paused server is read'
        Get-HVCatchUpSaid 'K-1' | Should -Not -Match 'Bring it up again'
    }

    # Given a server of the old cluster that is down, that was never taken out, and that has the name (not the tag) of a server of the new
    # cluster; Then its absence is not explained by the name.
    It 'S-CATCH-38: a server that is down is not explained by its name when the service tags differ' {
        $of = $global:HVAcross.Clusters['AZL-OLD']
        $of.Nodes = @($of.Nodes) + @([pscustomobject]@{ Name = 'REAL-01'; Fqdn = 'real-01.corp.example'; State = 'Down' })
        $global:HVCatchUp.Old['REAL-01'] = 'ABC9999'
        $null = Invoke-HVCatchUp
        Get-HVCatchUpSaid 'K-1' | Should -Not -Match 'REAL-01 is down: it is the server REAL-01 of AZL-REAL now'
    }

    # Given no old cluster any more, and VMs on this server that do not fit; Then the advice does not speak of VMs of an old cluster, nor
    # of its first server that will join.
    It 'S-CATCH-39: without an old cluster, the advice about the room does not speak of one' {
        $global:HVJoin.Of.Remove('AZL-N1')
        $global:HVCatchUp.Memory = 10
        $null = Invoke-HVCatchUp -Answers @('1', '3', 'y')
        Get-HVCatchUpSaid 'K-4' | Should -Not -Match 'the VMs of the old cluster alone do not fit either'
        Get-HVCatchUpSaid 'K-4' | Should -Not -Match 'until the first server of the old cluster has joined'
    }

    # Given that the VMs of the old cluster fit alone, and those of this server do not; Then what comes after step 16 is step 17, and the
    # list has the order that line K-4 advises.
    It 'S-CATCH-40: the order of the list is the one that the line of the room advises' {
        $global:HVCatchUp.Memory = 13
        $null = Invoke-HVCatchUp
        Get-HVCatchUpSaid 'K-4' | Should -Match 'Move them first \(step 16\), take the old cluster down \(step 17\)'
        $steps = @(Get-HVCatchUpPieces | Select-Object -Skip 2 | ForEach-Object { ("$_" -split ' \| ')[-1] })
        ($steps | Select-Object -Unique) -join ' > ' | Should -Be '16 > 17 > 13, 14, 18 > 5'
    }

    # The same with VMs that do not fit at all: what comes next is not the move that K-4 says cannot end.
    It 'S-CATCH-41: what comes next is not a step that the line of the room says cannot end' {
        $global:HVCatchUp.Memory = 9
        $null = Invoke-HVCatchUp
        Get-HVCatchUpSaid 'K-4' | Should -Match 'the VMs of the old cluster alone do not fit either'
        Get-HVCatchUpSaid 'What comes next' | Should -Not -Match 'What comes next: The VMs of AZL-OLD move to AZL-REAL \(step 16\)\.$'
    }

    # Given one move of step 5 that was done, one that did not happen and one that was cut off; Then the first row counts one.
    It 'S-CATCH-42: only the VMs that were moved count as moved' {
        $no = New-HVCatchUpMove -Name 'APP-VM-07' -Id '66666666-6666-4666-8666-666666666666' -Result 'not moved: Access is denied'
        $cut = New-HVCatchUpMove -Name 'APP-VM-08' -Id '77777777-7777-4777-8777-777777777777' -Way 'to the cluster' -Result 'moving'
        Set-HVCatchUpMoves -More @($no, $cut)
        $own = Get-CatchUpOwn -Cfg (New-HVCfg -Extra @{ ClusterName = 'AZL-OLD' })
        @(Get-CatchUpOwnRows -Own $own | Where-Object { $_.Read -eq 'VMs that step 5 moved' })[0].Value | Should -Be '1'
    }

    # Given VMs that are off now and that need more memory than the new cluster has; Then the line of the memory names them: they will be
    # started there one day.
    It 'S-CATCH-43: the memory of the VMs that are off is named, for they will be started' {
        foreach ($row in @($global:HVAcross.Rows | Where-Object { $_.name -like 'APP-VM-*' })) {
            $row.state = 'Off'; $row.running = $false; $row.memNeedGB = 64
        }
        $null = Invoke-HVCatchUp
        Get-HVCatchUpSaid 'K-4' | Should -Match '(192|are off|when they start|started)'
    }

    # Given everything was read, and the VMs that run need more memory than AZL-REAL has; When C runs to its end; Then line K-4 is a warning
    # that says what to do, the row of the last task says that not all the VMs fit, and the run is done; and when the roles of AZL-OLD could
    # not be read besides, that row has gaps and the run is not complete; So that the first page says of a catch-up that read everything
    # that it went well, and never of one that read a part; As measured by the lines, the row of task CU.6 and the exit codes.
    It 'S-CATCH-124: VMs that do not all fit are advice and no gap; a sum of which a part was not read is one' {
        $global:HVCatchUp.Memory = 9
        Invoke-HVCatchUp | Should -Be 0
        Get-HVCatchUpSaid 'K-4' | Should -Match '^WARN K-4 MISSING: the VMs need 8 GB of memory '
        @(Get-HVConsoleMatch '^  CU\.6  ')[0] | Should -Match ' OK '
        Get-HVCatchUpConsole | Should -Match 'the first is the room for the VMs; not all the VMs fit on AZL-REAL as it is \(K-4\)'
        $global:HVCatchUp.RolesFail = 'Access is denied.'
        Invoke-HVCatchUp | Should -Be 1
        Get-HVCatchUpSaid 'K-4' | Should -Match '^FAIL K-4 MISSING: .*; but whether a stopped role hides a VM could not be read'
        @(Get-HVConsoleMatch '^  CU\.6  ')[0] | Should -Match ' GAPS '
    }
}
