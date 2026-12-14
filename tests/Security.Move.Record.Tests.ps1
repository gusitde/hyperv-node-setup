# Security of phase 5: a forged record (HyperV-Node.moves.json). The record steers later runs, so nothing in it is taken as it stands: a folder
# that lies outside the places the wizard may use, a node name with a space, an id that is no GUID, a proof for another cluster or one that
# claims the cluster's care was proven, an open entry for a VM that does not exist, a record of another computer, broken JSON. Each is
# ignored or refused as the design says, and nothing is moved or changed by it (counted with the call log of the world). ASCII only: a
# character that reorders text is written into the file as its \u escape.

BeforeDiscovery {
    . (Join-Path $PSScriptRoot 'Helpers/Extra.MoveHostile.ps1')
    $broken = @(@{ Label = 'broken JSON'; Text = '{ nope' }, @{ Label = 'an array'; Text = '[1, 2, 3]' }, @{ Label = 'a text'; Text = '"just text"' }
        @{ Label = 'null'; Text = 'null' }, @{ Label = 'a number'; Text = '12' }, @{ Label = 'an empty file'; Text = '' }
        @{ Label = 'a cut file'; Text = '{ "_computer": "HV-NODE-01", "proof": null, "moves": [ { "id": ' })
    $badProofs = @(@{ Label = 'another cluster'; Cluster = 'OTHER-CL'; Node = 'azl-n1.corp.example'; Care = 'proven'; Other = $true }
        @{ Label = 'a node name with a space'; Cluster = 'AZL-OLD'; Node = 'azl n1'; Care = 'proven'; Other = $false }
        @{ Label = 'a cluster name with a quote'; Cluster = "AZL';calc"; Node = 'azl-n1.corp.example'; Care = 'proven'; Other = $false }
        @{ Label = 'a cluster name with a space'; Cluster = 'AZL OLD'; Node = 'azl-n1.corp.example'; Care = 'proven'; Other = $false }
        @{ Label = 'no node'; Cluster = 'AZL-OLD'; Node = ''; Care = 'proven'; Other = $false })
    $cares = @('PROVEN', 'proven ', 'proven; Remove-Item C:\', 'true', 'yes', '')
    $ghosts = @(@{ Way = 'to this server'; Result = 'role removed' }, @{ Way = 'to this server'; Result = 'removing role' }
        @{ Way = 'to the cluster'; Result = 'moving' }, @{ Way = 'to the cluster'; Result = 'moved' })
}

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Six = @('Remove-ClusterGroup', 'Add-ClusterVirtualMachineRole', 'Move-VM', 'Connect-VMNetworkAdapter', 'Disconnect-VMNetworkAdapter')
    # The line that a record that cannot be read gives (the design's sentence).
    function script:Get-BrokenFail {
        $p = [regex]::Escape((Get-HVMoveRecordPath))
        return ("^  FAIL  The record of the moves $p cannot be read \(.+\)\. It is never taken for an empty record and never written over: " +
            "put $p\.bak in its place, or move the broken file away, then start phase 5 again\.$")
    }
}
AfterAll { Restore-HVEnvironment }

Describe 'A record that cannot be read (<Label>)' -ForEach $broken {
    BeforeAll {
        $cfg = Initialize-HVHostile
        $null = Add-HVHostileVm -W $global:HVWorld -Name 'APP-NEW01' -Where 'host'
        $null = Set-HVMoveRecord -Text $Text
        $script:Before = Get-HVRecordBytes
        $script:Run = Invoke-HVHostileRun -Cfg $cfg -Answers @('3', '1', '1')
    }
    It 'phase 5 stops with exit 1 and the sentence of the design, before the page, with no question' {
        $script:Run.Code | Should -Be 1
        @($script:Run.Console | Where-Object { $_ -match (Get-BrokenFail) }).Count | Should -Be 1
        @($script:Run.Console | Where-Object { $_ -match '^==== STATE ' }).Count | Should -Be 0
        @($global:HVPrompts).Count | Should -Be 0
    }
    It 'nothing is changed or moved, and the file is not touched: no temp file, no .bak, the same bytes' {
        $script:Run.Changes | Should -Be @()
        @($script:Run.Calls | Where-Object { $_.Name -in $script:Six }).Count | Should -Be 0
        Test-HVSameBytes -A $script:Before -B (Get-HVRecordBytes) | Should -BeTrue
        Test-Path -LiteralPath ((Get-HVMoveRecordPath) + '.tmp') | Should -BeFalse
        Test-Path -LiteralPath ((Get-HVMoveRecordPath) + '.bak') | Should -BeFalse
        $script:Run.Remote | Should -Be 0
    }
}

Describe 'A record written on another computer (<Label>)' -ForEach @(
    @{ Label = 'OTHER-HOST'; Computer = 'OTHER-HOST'; Shown = 'OTHER-HOST'; Keep = 'OTHER-HOST' }
    @{ Label = 'a control character'; Computer = "ab$([char]0x1B)cd"; Shown = 'ab?cd'; Keep = 'another-computer' }
    @{ Label = 'a reordering character'; Computer = "ab$([char]0x202E)cd"; Shown = 'ab?cd'; Keep = 'another-computer' }
    @{ Label = 'a near name'; Computer = 'HV-NODE-011'; Shown = 'HV-NODE-011'; Keep = 'HV-NODE-011' }
) {
    BeforeAll {
        $cfg = Initialize-HVHostile
        $entry = New-HVRecordVm -Where 'azl-n1' -Way 'to this server' -Result 'role removed' -Group (New-HVMoveGroupEntry -Name 'APP-NEW01')
        $null = Remove-HVMoveRole -VMId (Get-HVMoveVmOn -W $global:HVWorld -Where 'azl-n1' -Name 'APP-NEW01').VMId -Resources $true -Force $true
        $null = Set-HVForgedRecord -Moves @($entry) -Computer $Computer
        $script:Before = Get-HVRecordBytes
        # Flow I, and a no to its question: the path is not proven, because the record of another computer is not used.
        $script:Run = Invoke-HVHostileRun -Cfg $cfg -Answers @('2', 'n')
    }
    It 'a WARN line names the computer cleaned and says the file is not used; the path is not proven' {
        $warn = '^  WARN  .* was written on ' + [regex]::Escape($Shown) + ': it is not used\. Before the first move or change of a cluster ' +
            'role, phase 5 copies it to .*HyperV-Node\.moves\.' + [regex]::Escape($Keep) + '\.json and then writes this server''s own ' +
            'record in its place; when that copy cannot be made, nothing is changed\.$'
        @($script:Run.Console | Where-Object { $_ -match $warn }).Count | Should -Be 1
        @($script:Run.Console | Where-Object { $_ -match '\.bak' }).Count | Should -Be 0
        @($script:Run.Console | Where-Object { $_ -match "^  INFO  The path is not proven yet for AZL-OLD: 'Prove the path'" }).Count | Should -Be 1
        Get-HVUnsafeLines -Console $script:Run.Console | Should -Be @()
    }
    It 'its open entry is not used: no line about a VM left half done, no "Finish what was left"; flow I asks first, and a no ends it' {
        @($script:Run.Console | Where-Object { $_ -match 'WITHOUT the cluster|left half done|Finish what was left' }).Count | Should -Be 0
        @($script:Run.Console | Where-Object { $_ -match '^  WARN  The path is not proven for AZL-OLD: ' }).Count | Should -Be 1
        @($script:Run.Console | Where-Object { $_ -match 'Move VMs although the path is not proven\?' }).Count | Should -Be 1
        @($script:Run.Console | Where-Object { $_ -match '^  INFO  You said no: nothing is moved over a path that is not proven\.$' }).Count | Should -Be 1
        $script:Run.Code | Should -Be 2
    }
    It 'after the no nothing is moved or changed, and the file is the same bytes' {
        $script:Run.Changes | Should -Be @()
        Test-HVSameBytes -A $script:Before -B (Get-HVRecordBytes) | Should -BeTrue
    }
}

Describe 'A proof that is no proof for this cluster: <Label>' -ForEach $badProofs {
    BeforeAll {
        $cfg = Initialize-HVHostile
        $null = Add-HVHostileVm -W $global:HVWorld -Name 'APP-NEW01' -Where 'host'
        $proof = [ordered]@{ cluster = $Cluster; node = $Node; at = '2026-12-08 10:00:00'; care = $Care; careWhy = ''; clustered = $null }
        $null = Set-HVForgedRecord -Proof $proof
        $script:Before = Get-HVRecordBytes
        # Each flow, and a no to its question: such a proof is none, so the path is not proven.
        $script:In = Invoke-HVHostileRun -Cfg $cfg -Answers @('2', 'n')
        $script:Out = Invoke-HVHostileRun -Cfg $cfg -Answers @('3', 'n')
    }
    It 'the page says the path is not proven yet, and names the other cluster only when the proof is for a cluster with a good name' {
        @($script:In.Console | Where-Object { $_ -match "^  INFO  The path is not proven yet for AZL-OLD" }).Count | Should -Be 1
        $other = @($script:In.Console | Where-Object { $_ -match 'the record proves it for OTHER-CL, another cluster' }).Count
        $other | Should -Be ([int]$Other)
        @($script:In.Console | Where-Object { $_ -match 'let the test VM go without stopping it' }).Count | Should -Be 0
        Get-HVUnsafeLines -Console $script:In.Console | Should -Be @()
    }
    It 'flow I and flow O ask with the same sentence before they move; after a no the exit code is 2 and nothing is changed' {
        foreach ($run in $script:In, $script:Out) {
            $run.Code | Should -Be 2
            @($run.Console | Where-Object { $_ -match '^  WARN  The path is not proven for AZL-OLD: ' }).Count | Should -Be 1
            @($run.Console | Where-Object { $_ -match 'Move VMs although the path is not proven\?' }).Count | Should -Be 1
            $run.Changes | Should -Be @()
            @($run.Calls | Where-Object { $_.Name -in $script:Six }).Count | Should -Be 0
        }
        Test-HVSameBytes -A $script:Before -B (Get-HVRecordBytes) | Should -BeTrue
    }
}

Describe 'A proof for this cluster that claims the care was proven with the text <Care>' -ForEach @($cares | ForEach-Object { @{ Care = $_ } }) {
    BeforeAll {
        $cfg = Initialize-HVHostile
        $proof = [ordered]@{ cluster = 'AZL-OLD'; node = 'azl-n1.corp.example'; at = '2026-12-08 10:00:00'; care = $Care; careWhy = ''; clustered = $null }
        $null = Set-HVForgedRecord -Proof $proof
        $script:Run = Invoke-HVHostileRun -Cfg $cfg -Answers @('4')
    }
    It 'only the exact word proven counts: the page says the cluster''s care was not tried' {
        @($script:Run.Console | Where-Object { $_ -match "the cluster's care was not tried with the test VM\.$" }).Count | Should -Be 1
        @($script:Run.Console | Where-Object { $_ -match 'let the test VM go without stopping it' }).Count | Should -Be 0
        $script:Run.Changes | Should -Be @()
    }
}

Describe 'An open entry for a VM that does not exist (<Way>, <Result>)' -ForEach $ghosts {
    BeforeAll {
        $cfg = Initialize-HVHostile
        $entry = New-HVRecordVm -Where 'host' -Way $Way -Result $Result
        $entry.id = [guid]::NewGuid().ToString()
        $null = Set-HVForgedRecord -Moves @($entry)
        $script:Before = Get-HVRecordBytes
        $script:Run = Invoke-HVHostileRun -Cfg $cfg -Answers @('4')
        Set-HVCanAsk $false
        $script:Quiet = Invoke-HVHostileRun -Cfg $cfg -Answers @()
        Set-HVCanAsk $true
    }
    It 'the page says the VM was found neither here nor on a usable node; nothing is offered for it, nothing is changed' {
        @($script:Run.Console | Where-Object { $_ -match '^  WARN  APP-NEW01 was found neither here nor on a usable node; not asked: ' }).Count | Should -Be 1
        @($script:Run.Console | Where-Object { $_ -match 'Finish what was left' }).Count | Should -Be 0
        $script:Run.Changes | Should -Be @()
        @($script:Run.Calls | Where-Object { $_.Name -in $script:Six }).Count | Should -Be 0
        Test-HVSameBytes -A $script:Before -B (Get-HVRecordBytes) | Should -BeTrue
    }
    It 'the page is not locked for it: a lock that nothing can lift would close phase 5 for good, so the usual four choices stay' {
        @($script:Run.Console | Where-Object { $_ -match '^     \d\) ' }) | Should -Be @(
            '     1) Prove the path: make a test VM in the cluster and move it to this server'
            '     2) Move VMs from the cluster to this server'
            '     3) Move VMs from this server to the cluster'
            '     4) Back to the first page')
    }
    It 'a session that cannot ask: the same line, exit 1 because something is left half done, and the record is not written' {
        $script:Quiet.Code | Should -Be 1
        @($script:Quiet.Console | Where-Object { $_ -match '^  WARN  APP-NEW01 was found neither here' }).Count | Should -Be 1
        $script:Quiet.Changes | Should -Be @()
        Test-HVSameBytes -A $script:Before -B (Get-HVRecordBytes) | Should -BeTrue
    }
}

Describe 'An open entry whose id is <Id> (no GUID): the entry is not read' -ForEach @(
    @{ Id = 'not-a-guid' }, @{ Id = 'C:\Windows\System32' }, @{ Id = "x'; Remove-Item C:\ -Recurse #" }, @{ Id = '6f1c2b3a-4d5e-4f60-8a7b-9c0d1e2f3a4bx' }
) {
    BeforeAll {
        $cfg = Initialize-HVHostile
        $entry = New-HVRecordVm -Where 'azl-n1' -Way 'to this server' -Result 'role removed' -Group (New-HVMoveGroupEntry -Name 'APP-NEW01')
        $null = Remove-HVMoveRole -VMId (Get-HVMoveVmOn -W $global:HVWorld -Where 'azl-n1' -Name 'APP-NEW01').VMId -Resources $true -Force $true
        $entry.id = $Id
        $null = Set-HVForgedRecord -Moves @($entry)
        $script:Before = Get-HVRecordBytes
        $script:Run = Invoke-HVHostileRun -Cfg $cfg -Answers @('4')
    }
    It 'the page says nothing about a VM left half done and offers the usual choices; nothing is changed, the file is the same bytes' {
        @($script:Run.Console | Where-Object { $_ -match 'WITHOUT the cluster|left half done|Finish what was left|neither here nor' }).Count | Should -Be 0
        @($script:Run.Console | Where-Object { $_ -match '^     \d\) ' }).Count | Should -Be 4
        $script:Run.Changes | Should -Be @()
        Test-HVSameBytes -A $script:Before -B (Get-HVRecordBytes) | Should -BeTrue
    }
}
