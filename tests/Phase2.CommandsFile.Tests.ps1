# Phase 2 and the commands file for a domain administrator (Cluster/Commands.ps1, Phases/Link.ps1): it never outlives the run
# that wrote it as if it were current. Its head names the date and time, the host, the cluster and the nodes that confirmed in
# that run. A later run of phase 2 sets an earlier file aside (renamed with the ending .old, an older .old replaced) when it
# passes the identity check and reaches its dry run, and when the identity check refuses the link; an INFO line says so.
# The case that went wrong once: run 1 saves a file that names AZL-N3, AZL-N3 then leaves the cluster, and run 2 completes or is refused:
# no current file names AZL-N3 any more. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Nodes3 = @(@{ Name = 'AZL-N1'; State = 0 }, @{ Name = 'AZL-N2'; State = 0 }, @{ Name = 'AZL-N3'; State = 0 })
    # Run 1: Active Directory refuses the account that runs the wizard, so the commands file is saved (exit 3).
    function script:Invoke-RefusedRun {
        $global:HVWorld.AdFail = '*'
        $global:HVAdRefusal = 'Access is denied'
        Invoke-HVLinkRun | Should -Be 3
        $global:HVWorld.AdFail = $null
        $global:HVAdRefusal = ''
        Test-Path -LiteralPath $script:File -PathType Leaf | Should -BeTrue
        return (Get-Content -LiteralPath $script:File -Raw)
    }
    function script:Get-AsideLine {
        return ("INFO The commands for a domain administrator that an earlier run saved were set aside: $script:File is now $script:Old. " +
            'They may no longer fit the cluster: do not run them.')
    }
}
AfterAll {
    Remove-Item 'function:global:Find-ClusterReal' -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'The commands file names the run that wrote it' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
        Install-HVMocksRealFindCluster
        Set-HVDefaultAnswer 'yes'
        Mock Get-TimeStamp { '2026-12-08 09:41' }
        $script:File = Join-Path (Get-HVFolder) 'HyperV-Node.delegation-commands.txt'
    }

    It 'its head: the date and time, this host, the cluster, the nodes that confirmed, and that it holds for that run only' {
        $null = Invoke-RefusedRun
        $lines = @(Get-Content -LiteralPath $script:File)
        $lines[0] | Should -BeExactly '# Constrained delegation for Hyper-V live migration between HV-NODE-01 and the cluster AZL-OLD, both ways.'
        $lines[1] | Should -BeExactly '# Saved 2026-12-08 09:41 on HV-NODE-01 by phase 2, for the cluster AZL-OLD.'
        $lines[2] | Should -BeExactly '# The nodes that confirmed themselves in that run as nodes of AZL-OLD: AZL-N1, AZL-N2, AZL-N3.'
        $lines[3] | Should -BeExactly ('# These commands hold for that run only: a later run of phase 2 sets this file aside as a file that ends ' +
            'in .old. Never run that one.')
    }
    It 'a node that was left out is not among the nodes that confirmed' {
        Set-HVNodeUnasked -W $global:HVWorld -Node 'AZL-N3' -Kind 'Port'
        $null = Invoke-RefusedRun
        @(Get-Content -LiteralPath $script:File)[2] | Should -BeExactly '# The nodes that confirmed themselves in that run as nodes of AZL-OLD: AZL-N1, AZL-N2.'
    }
}

Describe 'A later run of phase 2 sets the file of an earlier run aside' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
        Install-HVMocksRealFindCluster
        Set-HVDefaultAnswer 'yes'
        $script:File = Join-Path (Get-HVFolder) 'HyperV-Node.delegation-commands.txt'
        $script:Old = "$script:File.old"
    }

    It 'run 2 passes the identity check and completes: the file is set aside before the dry run, with its INFO line, exit 0' {
        $first = Invoke-RefusedRun
        Invoke-HVLinkRun | Should -Be 0
        Test-Path -LiteralPath $script:File | Should -BeFalse
        Get-Content -LiteralPath $script:Old -Raw | Should -BeExactly $first
        @($global:HVLines | Where-Object { $_ -ceq (Get-AsideLine) }).Count | Should -Be 1
        $console = @($global:HVConsole)
        $aside = [array]::IndexOf($console, @($console | Where-Object { $_ -match 'were set aside' })[0])
        $dry = [array]::IndexOf($console, @($console | Where-Object { $_ -match 'Dry run first' })[0])
        $aside | Should -BeGreaterThan -1
        $aside | Should -BeLessThan $dry
    }
    It "a node that leaves the cluster: AZL-N3 leaves the cluster and says DAG01, run 2 completes: no current file names AZL-N3" {
        $null = Invoke-RefusedRun
        (Get-HVNodeTrace -Node 'AZL-N3').Commands | Should -BeGreaterThan 0
        $two = @($script:Nodes3[0], $script:Nodes3[1])
        $global:HVWorld.Cluster.Nodes = $two
        Set-HVClusterSelf -W $global:HVWorld -Name 'AZL-OLD' -Nodes $two
        Set-HVNodeSays -W $global:HVWorld -Node 'AZL-N3' -Cluster 'DAG01'
        Invoke-HVLinkRun | Should -Be 0
        (Get-HVNodeTrace -Node 'AZL-N3').Commands | Should -Be 0
        (Get-HVNodeTrace -Node 'AZL-N3').Writes | Should -Be 0
        Test-Path -LiteralPath $script:File | Should -BeFalse
    }
    It 'run 2 is refused by the identity check (<Label>): the file is set aside after the FAIL line, nothing written, exit 1' -ForEach @(
        @{ Label = "the cluster's account is gone"; Set = { $global:HVWorld.AD.Remove('AZL-OLD') } }
        @{ Label = 'the cluster names another cluster itself'; Set = { Set-HVClusterSelf -W $global:HVWorld -Name 'DAG01' -Nodes $script:Nodes3 } }
        @{ Label = 'a node that is Up says DAG01'; Set = { Set-HVNodeSays -W $global:HVWorld -Node 'AZL-N2' -Cluster 'DAG01' } }) {
        $first = Invoke-RefusedRun
        & $Set
        Invoke-HVLinkRun | Should -Be 1
        Test-Path -LiteralPath $script:File | Should -BeFalse
        Get-Content -LiteralPath $script:Old -Raw | Should -BeExactly $first
        $fail = @($global:HVLines | Where-Object { $_ -match '^FAIL The link with AZL-OLD: ' })
        $fail.Count | Should -Be 1
        $global:HVLines[-1] | Should -BeExactly (Get-AsideLine)
        @($global:HVAdCalls).Count | Should -Be 0
    }
    It 'run 2 refused again by Active Directory: the new file is current, the file of run 1 is the .old one' {
        $global:HVWorld.ClusterResult.Nodes = @($global:HVWorld.ClusterResult.Nodes[0], $global:HVWorld.ClusterResult.Nodes[1])
        $global:HVWorld.Cluster.Nodes = @($script:Nodes3[0], $script:Nodes3[1])
        $first = Invoke-RefusedRun
        $global:HVWorld.Cluster.Nodes = $script:Nodes3
        $second = Invoke-RefusedRun
        $second | Should -Not -BeExactly $first
        Get-Content -LiteralPath $script:Old -Raw | Should -BeExactly $first
        $second | Should -Match "'AZL-N3\$'"
    }
    It 'an older .old is replaced' {
        Set-Content -LiteralPath $script:Old -Value '# a file of a much older run'
        $first = Invoke-RefusedRun
        Invoke-HVLinkRun | Should -Be 0
        Get-Content -LiteralPath $script:Old -Raw | Should -BeExactly $first
    }
    It 'without a file of an earlier run nothing is set aside and no line says so' {
        Invoke-HVLinkRun | Should -Be 0
        (Get-HVLineMatch 'set aside').Count | Should -Be 0
        Test-Path -LiteralPath $script:Old | Should -BeFalse
    }
    It 'a run that never reaches the identity check (the cluster does not answer) leaves the file as it is' {
        $first = Invoke-RefusedRun
        $before = @(Get-HVCimSessions 'azl-old.corp.example').Count
        $global:HVWorld.ClusterCimThrow = 'The RPC server is unavailable.'
        Invoke-HVLinkRun | Should -Be 1
        (Get-HVLineMatch "^WARN 'AZL-OLD' could not be read: The RPC server is unavailable\.$").Count | Should -Be 1
        @(Get-HVCimSessions 'azl-old.corp.example').Count | Should -Be $before -Because 'the cluster was never asked itself in run 2'
        Get-Content -LiteralPath $script:File -Raw | Should -BeExactly $first
        (Get-HVLineMatch 'set aside').Count | Should -Be 0
    }
    It 'a file that cannot be set aside: a WARN line says so and what to do, the run goes on' {
        $null = Invoke-RefusedRun
        Mock Move-Item { throw 'The process cannot access the file because it is being used by another process.' }
        Invoke-HVLinkRun | Should -Be 0
        $warn = "WARN The commands file of an earlier run, $script:File, could not be set aside (The process cannot access the file because " +
            'it is being used by another process.). It may no longer fit the cluster: do not run it, delete it.'
        @($global:HVLines | Where-Object { $_ -ceq $warn }).Count | Should -Be 1
    }
}
