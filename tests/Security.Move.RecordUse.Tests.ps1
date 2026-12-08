# Security of phase 5: what a forged record may steer. A folder that the record names for a VM is used only where it may lie (a workload volume that
# the cluster lists now, or under Hyper-V's folder of the settings here); a role name goes to the cluster only as the value of -Name and only
# when it is a text of at most 200 characters; a note that a repair was not safe holds only for this cluster. The fields of an entry are read
# one by one: an id that is no GUID, a way of none of the four, a node name with a space, a care that is not the exact word. Each run proves
# the commands that ran (call log of the world, with their values), where the VM is afterwards, and the record read back. ASCII only.

BeforeDiscovery {
    . (Join-Path $PSScriptRoot 'Helpers/Extra.MoveHostile.ps1')
    $esc = [string][char]0x1B; $bidi = [string][char]0x202E
    $outBad = @('C:\Windows\System32', 'C:\ClusterStorage\Infrastructure_1\APP-NEW01', 'C:\ClusterStorage\Volume1\..\Volume2\x', '\\evil\C$\x',
        'C:\ClusterStorage\Volume9\x', 'D:\Data\x', 'C:\ClusterStorage\Volume1\CON', 'C:\ClusterStorage\Volume1', "C:\ClusterStorage\Volume1\x$esc",
        "C:\ClusterStorage\Volume1\x$bidi", ('C:\ClusterStorage\Volume1\' + ('a' * 240)), 'C:\ClusterStorage\Volume1\x\..', 'C:\ClusterStorage\Volume1\x.')
    $outFolders = @($outBad | ForEach-Object { @{ Folder = $_ } })
    $inBad = @('C:\Windows\System32', 'V:\Hyper-V\..\Windows\System32', 'V:\Hyper-V', 'V:\Hyper-VX\APP-NEW01', 'D:\Other\APP-NEW01', '\\evil\C$\x',
        "V:\Hyper-V\x$esc", "V:\Hyper-V\x$bidi", 'V:\Hyper-V\CON', 'V:\Hyper-V\x.')
    $inFolders = @($inBad | ForEach-Object { @{ Folder = $_ } })
    $same = "x'; Remove-Item C:\ -Recurse #"
    $roles = @(@{ Label = 'an injection'; Name = $same; Want = $same }, @{ Label = '200 characters'; Name = ('a' * 200); Want = ('a' * 200) }
        @{ Label = 'a control character'; Name = "ab${esc}[2Jcd"; Want = 'ab?[2Jcd' }, @{ Label = '201 characters'; Name = ('a' * 201); Want = '' }
        @{ Label = '300 characters'; Name = ('a' * 300); Want = '' }, @{ Label = 'an empty name'; Name = ''; Want = '' })
    $ids = @($null, 'not-a-guid', '', '6f1c2b3a-4d5e-4f60-8a7b-9c0d1e2f3a4bx', 'C:\Windows', "x'; calc", ('a' * 60), 12345)
    $sameIds = @('{6F1C2B3A-4D5E-4F60-8A7B-9C0D1E2F3A4B}', ' 6F1C2B3A-4D5E-4F60-8A7B-9C0D1E2F3A4B ')
    $careWords = @('PROVEN', 'proven ', 'proven; calc', 'true', '', 5, $true)
    $ways = @('To This Server', 'to this server ', 'sideways', '', 'to the cluster; calc', 5)
    $nodes = @(@{ Name = 'AZL N1'; Want = '' }, @{ Name = "AZL';calc"; Want = '' }, @{ Name = ('a' * 64); Want = '' }, @{ Name = '-AZL'; Want = '' }
        @{ Name = 'AZL-N1'; Want = 'AZL-N1' }, @{ Name = 'azl-n1.corp.example'; Want = 'azl-n1.corp.example' }, @{ Name = "AZL-N1$esc"; Want = '' })
    $folders = @('V:\Hyper-V\..\Windows', '\\evil\C$\x', 'V:\x|y', 'V:\x*', 'V:/x', "V:\x$esc", "V:\x$bidi", 'V:\CON', 'V:\x.', 'V:\',
        ('V:\' + ('a' * 240)), 'V:\a\\b', 'V:\a:b', 'C:\ClusterStorage\Volume1\..')
    $repairs = @(@{ Label = 'for another cluster'; Cluster = 'OTHER-CL'; Node = 'azl-n1.corp.example'; Shown = $false }
        @{ Label = 'for this cluster'; Cluster = 'AZL-OLD'; Node = 'azl-n1.corp.example'; Shown = $true }
        @{ Label = 'for this cluster, written in small letters'; Cluster = 'azl-old'; Node = 'azl-n2.corp.example'; Shown = $true }
        @{ Label = 'for a cluster whose name has a space'; Cluster = 'AZL OLD'; Node = 'azl-n1.corp.example'; Shown = $false })
}

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Six = @('Remove-ClusterGroup', 'Add-ClusterVirtualMachineRole', 'Move-VM', 'Connect-VMNetworkAdapter', 'Disconnect-VMNetworkAdapter')
    function script:Get-MoveFolderOf { param($Run) return @($Run.Calls | Where-Object { $_.Name -eq 'Move-VM' })[0].Args.DestinationStoragePath }
}
AfterAll { Restore-HVEnvironment }

Describe 'A folder that the record names for a VM that goes to the cluster: <Folder>' -ForEach $outFolders {
    BeforeAll {
        $cfg = Initialize-HVHostile
        $entry = New-HVRecordVm -Where 'host' -Way 'to this server' -Result 'moved' -FromFolder $Folder
        $null = Set-HVForgedRecord -Moves @($entry)
        $script:Run = Invoke-HVHostileRun -Cfg $cfg -Answers @('3', '1', '1')
    }
    It 'it is not used: the VM goes to a folder of its own on the volume that was chosen, as one value' {
        $script:Run.Code | Should -Be 0
        $script:Run.Changes | Should -Be @('Move-VM', 'Add-ClusterVirtualMachineRole')
        Get-MoveFolderOf -Run $script:Run | Should -BeExactly 'C:\ClusterStorage\Volume1\APP-NEW01'
        @($script:Run.Commands | Where-Object { $_ -match ("'" + [regex]::Escape($Folder) + "'") }).Count | Should -Be 0
    }
    It 'the VM is on the node and nowhere else, and the console shows no control or reordering character' {
        $vm = Get-HVMoveVmOn -W $global:HVWorld -Where 'azl-n1' -Name 'APP-NEW01'
        @(Get-HVMoveWhere -Id "$($vm.VMId)").Count | Should -Be 1
        Get-HVUnsafeLines -Console $script:Run.Console | Should -Be @()
        $script:Run.Remote | Should -Be 0
    }
}

Describe 'A folder that the record names for a VM that is on a workload volume of the cluster' {
    BeforeAll {
        $cfg = Initialize-HVHostile
        $entry = New-HVRecordVm -Where 'host' -Way 'to this server' -Result 'moved' -FromFolder 'C:\ClusterStorage\Volume2\Old\APP-NEW01'
        $null = Set-HVForgedRecord -Moves @($entry)
        $script:Run = Invoke-HVHostileRun -Cfg $cfg -Answers @('3', '1', '1')
    }
    It 'is used as it is when it lies on a volume the cluster lists, though another volume was chosen (the control of the cases above)' {
        $script:Run.Code | Should -Be 0
        Get-MoveFolderOf -Run $script:Run | Should -BeExactly 'C:\ClusterStorage\Volume2\Old\APP-NEW01'
        @((Read-MoveRecord).Moves)[-1].folder | Should -BeExactly 'C:\ClusterStorage\Volume2\Old\APP-NEW01'
    }
}

Describe 'A folder that the record names for a VM that comes to this server: <Folder>' -ForEach $inFolders {
    BeforeAll {
        $cfg = Initialize-HVHostile
        $entry = New-HVRecordVm -Where 'azl-n1' -Way 'to the cluster' -Result 'moved' -FromFolder $Folder
        $null = Set-HVForgedRecord -Moves @($entry)
        $script:Run = Invoke-HVHostileRun -Cfg $cfg -Answers @('2')
    }
    It 'it is not used: the VM goes to a folder of its own under Hyper-V''s folder of the settings, as one value' {
        $script:Run.Code | Should -Be 0
        $script:Run.Changes | Should -Be @('Remove-ClusterGroup', 'Move-VM')
        Get-MoveFolderOf -Run $script:Run | Should -BeExactly 'V:\Hyper-V\APP-NEW01'
        @($script:Run.Commands | Where-Object { $_ -match ("'" + [regex]::Escape($Folder) + "'") }).Count | Should -Be 0
        Get-HVUnsafeLines -Console $script:Run.Console | Should -Be @()
        $script:Run.Remote | Should -Be 0
    }
}

Describe 'A folder that the record names for a VM that comes to this server, under Hyper-V''s folder' {
    It 'is used as it is (the control of the cases above)' {
        $cfg = Initialize-HVHostile
        $entry = New-HVRecordVm -Where 'azl-n1' -Way 'to the cluster' -Result 'moved' -FromFolder 'V:\Hyper-V\Old\APP-NEW01'
        $null = Set-HVForgedRecord -Moves @($entry)
        $run = Invoke-HVHostileRun -Cfg $cfg -Answers @('2')
        $run.Code | Should -Be 0
        Get-MoveFolderOf -Run $run | Should -BeExactly 'V:\Hyper-V\Old\APP-NEW01'
    }
}

Describe 'A role named <Label> in the record: the VM goes back to the cluster' -ForEach $roles {
    BeforeAll {
        $cfg = Initialize-HVHostile
        $group = New-HVMoveGroupEntry -Name $Name
        $entry = New-HVRecordVm -Where 'host' -Way 'to this server' -Result 'moved' -Group $group
        $null = Set-HVForgedRecord -Moves @($entry)
        $script:Run = Invoke-HVHostileRun -Cfg $cfg -Answers @('3', '1', '1')
        $script:Id = "$((Get-HVMoveVmOn -W $global:HVWorld -Where 'azl-n1' -Name 'APP-NEW01').VMId)"
    }
    It 'the role is asked of the cluster as one value: its text when it fits, else without a name (the cluster names it)' {
        $script:Run.Code | Should -Be 0
        $script:Run.Changes | Should -Be @('Move-VM', 'Add-ClusterVirtualMachineRole')
        $call = @($script:Run.Calls | Where-Object { $_.Name -eq 'Add-ClusterVirtualMachineRole' })
        $call.Count | Should -Be 1
        "$($call[0].Args.Name)" | Should -BeExactly $Want
        "$($call[0].Args.VMId)" | Should -BeExactly $script:Id
    }
    It 'the Command line of the step holds it as one quoted constant, or has no -Name' {
        $line = @($script:Run.Commands | Where-Object { $_ -match '^Add-ClusterVirtualMachineRole ' })
        $line.Count | Should -Be 1
        $values = @(Get-HVParameterValues -Text $line[0] -Command 'Add-ClusterVirtualMachineRole' -Parameter 'Name')
        $values | Should -Be @($(if ($Want) { $Want } else { @() }))
        (Get-HVCommandTree -Text $line[0]).Errors.Count | Should -Be 0
        Get-HVUnsafeLines -Console $script:Run.Console | Should -Be @()
    }
}

Describe 'A note in the record that repairing Hyper-V''s report was not safe, <Label>' -ForEach $repairs {
    BeforeAll {
        $cfg = Initialize-HVHostile
        $repair = [ordered]@{ cluster = $Cluster; node = $Node; at = '2026-12-08 11:00' }
        $null = Set-HVForgedRecord -Repair $repair
        $script:Run = Invoke-HVHostileRun -Cfg $cfg -Answers @('4')
    }
    It 'is shown only when it is for this cluster, and changes nothing by itself' {
        $line = @($script:Run.Console | Where-Object { $_ -match "^  WARN  On 2026-12-08 11:00, repairing Hyper-V's report for a move with $Node changed" })
        $line.Count | Should -Be ([int]$Shown)
        $script:Run.Changes | Should -Be @()
        Get-HVUnsafeLines -Console $script:Run.Console | Should -Be @()
    }
}

Describe 'The fields of a forged record are read one by one' {
    BeforeEach { Reset-HV; Install-HVMocks }

    It 'an entry whose id is <_> is dropped' -ForEach $ids {
        $null = Set-HVForgedRecord -Moves @((New-HVForgedEntry -Set @{ id = $_ }), (New-HVForgedEntry))
        $moves = @((Read-MoveRecord).Moves)
        $moves.Count | Should -Be 1
        $moves[0].id | Should -BeExactly '6f1c2b3a-4d5e-4f60-8a7b-9c0d1e2f3a4b'
    }
    It 'an id in capitals, with braces or with spaces is the same id in one form' -ForEach $sameIds {
        $null = Set-HVForgedRecord -Moves @(New-HVForgedEntry -Set @{ id = $_ })
        @((Read-MoveRecord).Moves)[0].id | Should -BeExactly '6f1c2b3a-4d5e-4f60-8a7b-9c0d1e2f3a4b'
    }
    It 'an entry whose way is <_> is dropped: only the four ways of the design are read' -ForEach $ways {
        $null = Set-HVForgedRecord -Moves @((New-HVForgedEntry -Set @{ way = $_ }), (New-HVForgedEntry -Set @{ way = 'test back' }))
        @((Read-MoveRecord).Moves).Count | Should -Be 1
    }
    It 'a computer name <Name> in an entry and in the proof is read as <Want>; no good node, no proof' -ForEach $nodes {
        $proof = [ordered]@{ cluster = 'AZL-OLD'; node = $Name; at = '2026-12-08 10:00'; care = 'proven' }
        $null = Set-HVForgedRecord -Proof $proof -Moves @(New-HVForgedEntry -Set @{ from = $Name; to = $Name })
        $record = Read-MoveRecord
        @($record.Moves)[0].from | Should -BeExactly $Want
        @($record.Moves)[0].to | Should -BeExactly $Want
        if ($Want) { $record.Proof.node | Should -BeExactly $Want } else { $record.Proof | Should -BeNullOrEmpty }
    }
    It 'the folder <_> in an entry is read as no folder' -ForEach $folders {
        $null = Set-HVForgedRecord -Moves @(New-HVForgedEntry -Set @{ folder = $_; fromFolder = $_ })
        $entry = @((Read-MoveRecord).Moves)[0]
        $entry.folder | Should -BeExactly ''
        $entry.fromFolder | Should -BeExactly ''
    }
    It 'the folder C:\Windows\System32 is a path in the text of the rule, so it is kept; the flows above never use it' {
        $null = Set-HVForgedRecord -Moves @(New-HVForgedEntry -Set @{ fromFolder = 'C:\Windows\System32' })
        @((Read-MoveRecord).Moves)[0].fromFolder | Should -BeExactly 'C:\Windows\System32'
    }
    It 'a care that is not the exact word is skipped in a proof and none in an entry: <_>' -ForEach $careWords {
        $proof = [ordered]@{ cluster = 'AZL-OLD'; node = 'azl-n1'; at = '2026-12-08 10:00'; care = $_ }
        $null = Set-HVForgedRecord -Proof $proof -Moves @(New-HVForgedEntry -Set @{ way = 'test to the cluster'; care = $_ })
        $record = Read-MoveRecord
        $record.Proof.care | Should -BeExactly 'skipped'
        @($record.Moves)[0].care | Should -BeExactly ''
    }
    It 'a role of 300 characters is no role; the owners that are no computer names, and the long words, are left out' {
        $long = [ordered]@{ name = ('a' * 300); priority = 2000; preferred = @(); antiAffinity = @() }
        $fit = [ordered]@{ name = 'WEB'; priority = 'x'; preferred = @('AZL N1', "x';calc", 'AZL-N2'); antiAffinity = @(('c1' + [char]0x1B), ('a' * 300), 'c2')
            failoverThreshold = ('9' * 30); failoverPeriod = '6'; autoFailback = 'Prevent' }
        $second = New-HVForgedEntry -Set @{ group = $fit; id = [guid]::NewGuid().ToString() }
        $null = Set-HVForgedRecord -Moves @((New-HVForgedEntry -Set @{ group = $long }), $second)
        $moves = @((Read-MoveRecord).Moves)
        $moves[0].group | Should -BeNullOrEmpty
        $moves[1].group.name | Should -BeExactly 'WEB'
        $moves[1].group.priority | Should -Be 0
        @($moves[1].group.preferred) | Should -Be @('AZL-N2')
        @($moves[1].group.antiAffinity) | Should -Be @('c1?', 'c2')
        $moves[1].group.failoverThreshold | Should -BeExactly ''
    }
    It 'a card with a MAC address that is none is dropped, a VLAN that is none is empty, the MAC is one form' {
        $cards = @([ordered]@{ name = 'a'; mac = 'nope'; was = 'S'; now = 'S'; vlan = 'untagged' }
            [ordered]@{ name = 'b'; mac = '00-15-5d-0a-0b-0c'; was = 'S'; now = 'T'; vlan = 'VLAN 99999' }
            [ordered]@{ name = 'c'; mac = '00155D0A0B0D'; was = 'S'; now = 'T'; vlan = 'trunk' })
        $null = Set-HVForgedRecord -Moves @(New-HVForgedEntry -Set @{ cards = $cards })
        $got = @(@((Read-MoveRecord).Moves)[0].cards)
        $got.Count | Should -Be 2
        $got[0].mac | Should -BeExactly '00155D0A0B0C'
        $got[0].vlan | Should -BeExactly ''
        $got[1].vlan | Should -BeExactly 'trunk'
    }
    It 'the answer of Hyper-V for the test VM keeps only numbers of at most six digits' {
        $answer = [ordered]@{ ids = @(21026, '21026', 'x', $true, 12345678, -5); error = ('e' * 400) }
        $proof = [ordered]@{ cluster = 'AZL-OLD'; node = 'azl-n1'; at = '2026-12-08 10:00'; care = 'proven'; clustered = $answer }
        $null = Set-HVForgedRecord -Proof $proof
        $record = Read-MoveRecord
        @($record.Proof.clustered.ids) | Should -Be @(21026, 21026)
        $record.Proof.clustered.error | Should -BeExactly ''
    }
    It 'a list of entries that is no list is read without an error: <Label>' -ForEach @(
        @{ Label = 'a text'; Moves = 'text' }, @{ Label = 'a number'; Moves = 7 }, @{ Label = 'nothing'; Moves = $null }
        @{ Label = 'a list of texts'; Moves = @('a', 'b') }
    ) {
        $null = Set-HVForgedRecord -Moves $Moves
        $record = Read-MoveRecord
        $record.State | Should -Be 'ok'
        @($record.Moves).Count | Should -Be 0
    }
}
