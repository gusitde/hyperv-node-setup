# The catch-up (letter C): what was not read is never called done, and never called nothing, in the lines K-1 to K-5 and in the list of what
# is left. Each test says what must hold. The world is Helpers/Extra.CatchUp.ps1. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    # The piece of the VMs of the old cluster, and the one of the VMs that wait on this server.
    function script:Get-CuOldPiece { return @(Get-HVCatchUpPieces)[2] }
    function script:Get-CuHerePiece { return @(Get-HVCatchUpPieces)[3] }
    # One more server of the old cluster, down or paused, with its service tag. Nobody took it out.
    function script:Add-CuOldServer {
        param([string]$State = 'Down', [string]$Tag = 'ABC1233')
        $of = $global:HVAcross.Clusters['AZL-OLD']
        $of.Nodes = @($of.Nodes) + @([pscustomobject]@{ Name = 'AZL-N3'; Fqdn = 'azl-n3.corp.example'; State = $State })
        $global:HVCatchUp.Old['AZL-N3'] = $Tag
    }
    # The old cluster without a VM on a server that answers.
    function script:Clear-CuOldVms { $global:HVAcross.Rows = @($global:HVAcross.Rows | Where-Object { "$($_.computer)" -ne 'AZL-N1' }) }
}
AfterAll {
    Remove-Variable -Name HVWho, HVJoin, HVAcross, HVCatchUp -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'The catch-up: a done or an OK that nobody has seen' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVCatchUp
        Install-HVCatchUpMocks
    }

    # Given an old cluster with a server that is down and that nobody took out, and no VM on the server that answers; When C runs; Then
    # line K-1 reads MISSING, and the VMs of the old cluster are NOT KNOWN in the list, never done (S-CATCH-14).
    It 'S-CATCH-25: the VMs of a server that is down and not explained are never called done' {
        Add-CuOldServer
        Clear-CuOldVms
        $null = Invoke-HVCatchUp
        Get-HVCatchUpSaid 'K-1' | Should -Match 'AZL-N3 is down'
        Get-CuOldPiece | Should -Not -Match '\| done \|'
    }

    # The same with the lines of the room: what could not be read makes them NOT CHECKED, never OK (Room.ps1, its own words).
    It 'S-CATCH-26: the room is not called OK while a server of the old cluster is down and not explained' {
        Add-CuOldServer
        Clear-CuOldVms
        $null = Invoke-HVCatchUp
        Get-HVCatchUpSaid 'K-4', 'K-5' | Should -Not -Match '^OK K-4.* OK K-5'
    }

    # Given an old cluster whose roles could not be read, and no VM on its servers; When C runs; Then K-2 reads NOT CHECKED, and the list
    # does not say that no VM is left there.
    It 'S-CATCH-27: when the stopped roles could not be read, the list does not say done' {
        Clear-CuOldVms
        $global:HVCatchUp.RolesFail = 'Access is denied.'
        $null = Invoke-HVCatchUp
        Get-HVCatchUpText | Should -Match 'whether a stopped role hides a VM could not be read'
        Get-CuOldPiece | Should -Not -Match '\| done \|'
    }

    # Given a VM whose role has failed (its files cannot be reached), or that is pending, so that no server shows it; When C runs; Then it
    # is named, as one that a stopped role hides (S-CATCH-19).
    It 'S-CATCH-28: a VM whose role is <State> and that no server shows is named' -TestCases @(@{ State = 'Failed' }, @{ State = 'PartialOnline' },
        @{ State = 'Pending' }, @{ State = 'Unknown' }) {
        param($State)
        Clear-CuOldVms
        $global:HVCatchUp.Roles = @(@{ Name = 'PAYROLL-01'; Kind = 'VirtualMachine'; State = $State; Owner = 'AZL-N1' })
        $null = Invoke-HVCatchUp
        "$(Get-HVCatchUpSaid 'K-2') / $(Get-CuOldPiece)" | Should -Match 'PAYROLL-01'
    }

    # Given a stopped role whose VM is hidden, and another VM of the same name that shows; Then the hidden one is named all the same.
    It 'S-CATCH-29: a hidden VM is named also when another VM that shows has the name of its role' {
        $global:HVCatchUp.Roles = @(@{ Name = 'APP-VM-02'; Kind = 'VirtualMachine'; State = 'Offline'; Owner = 'AZL-N1'
                Id = '99999999-9999-4999-8999-999999999999' })
        $null = Invoke-HVCatchUp
        Get-HVCatchUpSaid 'K-2' | Should -Match 'no server shows the VM of 1 role\(s\) of AZL-OLD: APP-VM-02 \(Offline\)'
    }

    # Given a VM that was switched off on purpose and renamed since, so that its role has the old name; Then nobody is told to start it.
    It 'S-CATCH-30: a VM that shows under another name than its role is not called hidden' {
        $row = @($global:HVAcross.Rows | Where-Object { $_.name -eq 'APP-VM-01' })[0]
        $row.state = 'Off'; $row.running = $false
        $global:HVCatchUp.Roles = @(@{ Name = 'OLD-NAME-01'; Kind = 'VirtualMachine'; State = 'Offline'; Owner = 'AZL-N1'; Id = "$($row.id)" })
        $null = Invoke-HVCatchUp
        Get-HVCatchUpSaid 'K-2' | Should -Not -Match 'no server shows the VM|OLD-NAME-01'
    }

    # Given a VM whose move to this server was cut off after its role was taken off: it runs here, its entry is open; When C runs; Then it
    # counts as one that waits here, or as one that is not known, and is never "not brought by this wizard".
    It 'S-CATCH-31: a VM whose move by step 5 was cut off is not called one that this wizard did not bring' {
        $open = New-HVCatchUpMove -Name 'LOCAL-VM-1' -Id '44444444-4444-4444-8444-444444444444' -Result 'role removed'
        $global:HVAcross.Rows = @($global:HVAcross.Rows | Where-Object { $_.name -ne 'APP-VM-03' })
        Set-HVCatchUpMoves -More @($open)
        $null = Invoke-HVCatchUp
        "$(Get-HVCatchUpSaid 'K-3') / $(Get-CuHerePiece)" | Should -Not -Match 'Not brought by this wizard, and yours to decide: LOCAL-VM-1'
    }

    # Given VMs of the old cluster that somebody moved to this server by hand, before the wizard: no record knows them; Then the list does
    # not say that none waits here.
    It 'S-CATCH-32: VMs here that nobody noted are not called none' {
        $global:HVAcross.Rows = @($global:HVAcross.Rows | Where-Object { $_.name -ne 'APP-VM-03' })
        [System.IO.File]::Delete((Get-HVMoveRecordPath))
        $null = Invoke-HVCatchUp
        Get-HVCatchUpSaid 'K-3' | Should -Match 'yours to decide: LOCAL-VM-1'
        Get-CuHerePiece | Should -Not -Match 'none waits here \| done'
    }

    # Given one VM (one id) that stands on the old cluster and on this server; Then the run says so: two copies of one VM.
    It 'S-CATCH-33: a VM that stands on both sides is named' {
        $twin = New-HVAcrossRow -Name 'APP-VM-03' -Id '33333333-3333-4333-8333-333333333333' -On 'AZL-N1' -State 'Off'
        $global:HVAcross.Rows = @($global:HVAcross.Rows) + @($twin)
        $null = Invoke-HVCatchUp
        "$(Get-HVCatchUpSaid 'K-1', 'K-2', 'K-3') / $(Get-CuOldPiece) / $(Get-CuHerePiece)" | Should -Match '(both|twice|two copies|also on|same VM)'
    }

    # Given a VM whose disk could not be read; Then its size is not counted as 0 GB in a line that reads OK.
    It 'S-CATCH-34: a VM whose size could not be read does not count as nothing' {
        $row = @($global:HVAcross.Rows | Where-Object { $_.name -eq 'APP-VM-01' })[0]
        $row.usedGB = $null
        $row.factsWhy = @('its disk C:\ClusterStorage\UserStorage_1\APP-VM-01\Virtual Hard Disks\APP-VM-01.vhdx could not be read (Access is denied)')
        $null = Invoke-HVCatchUp
        Get-HVCatchUpSaid 'K-2', 'K-5' | Should -Match 'APP-VM-01.{0,200}could not be read|size .{0,60}not (read|known)'
    }
}
