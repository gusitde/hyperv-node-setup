# Security of phase 5, the proof of the path (HyperVNode/Phases/MoveProve.ps1). The wizard makes the test VM of the proof itself, and
# its name starts from the name of the test VM of the settings, which is data from outside.
#
# S-PROVE-14 A name from outside never becomes a folder, a cluster role or a part of a command.
#   Given   the setting VMName is a name that an attacker chose (a quote and a command, a control character, a parent path, 200
#           characters, ...), a name that phase 5 would take for a VM of Azure Local itself and never move, or a plain name,
#   When    "Prove the path" runs with every question answered yes,
#   Then    the test VM is made under a plain name (the name of the settings with "-path" when that is plain, else
#           HVNode-test-path), in its own folder under HVNode-PathTest on the chosen volume, and it is moved to this server,
#   So that what the wizard makes in the cluster lies where the operator chose, whatever the settings say,
#   As measured by the values that reached New-VM, the Command lines (each parses and holds no hostile name), the console (no
#           control or reordering character), and the commands that changed anything.
# ASCII only: a special character is built from its number. Fictional names only.

BeforeDiscovery {
    . (Join-Path $PSScriptRoot 'Helpers/Extra.MoveHostile.ps1')
    $plain = @('a device name')
    $kinds = @((Get-HVHostileNames).GetEnumerator() | ForEach-Object { @{ Label = $_.Key; Name = $_.Value; Plain = ($plain -contains $_.Key) } })
    $kinds += @{ Label = 'a name with spaces and brackets'; Name = 'db 02 (old)'; Plain = $true }
    $kinds += @{ Label = 'a colon'; Name = 'C:x'; Plain = $false }
    $kinds += @{ Label = 'a dot first'; Name = '.vm'; Plain = $false }
    $kinds += @{ Label = '71 characters'; Name = ('z' * 71); Plain = $true }
    $kinds += @{ Label = '72 characters'; Name = ('z' * 72); Plain = $false }
    $kinds += @{ Label = 'a name that phase 5 takes for a VM of Azure Local'; Name = ('a' * 24); Plain = $false }
    $kinds += @{ Label = 'a name that is one with a number after it'; Name = 'x-md'; Plain = $false }
}

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'The test VM of the proof when the test VM of the settings is named <Label>' -ForEach $kinds {
    BeforeAll {
        $cfg = Initialize-HVHostile -Extra @{ VMName = $Name }
        Install-HVProveWorld
        $script:Made = $(if ($Plain) { "$Name-path" } else { 'HVNode-test-path' })
        $script:Run = Invoke-HVHostileRun -Cfg $cfg -Answers @('1', '1', '1')
    }
    It 'S-PROVE-14: the test VM is made under a plain name in its folder under HVNode-PathTest, and no hostile name reaches a command' {
        Get-MoveProveName -Base $Name -Taken @() | Should -BeExactly $script:Made
        Get-MoveProveName -Base $Name -Taken @($script:Made) | Should -BeExactly "$($script:Made)-2"
        $script:Run.Code | Should -Be 0
        $script:Run.Changes | Should -Be @('New-VM', 'Add-ClusterVirtualMachineRole', 'Remove-ClusterGroup', 'Move-VM')
        $script:Run.Remote | Should -Be 0
        $call = @($script:Run.Calls | Where-Object { $_.Name -eq 'New-VM' })
        $call.Count | Should -Be 1
        $call[0].Args.Name | Should -BeExactly $script:Made
        $call[0].Args.Path | Should -BeExactly 'C:\ClusterStorage\Volume1\HVNode-PathTest'
        $disk = "C:\ClusterStorage\Volume1\HVNode-PathTest\$($script:Made)\Virtual Hard Disks\$($script:Made).vhdx"
        $call[0].Args.NewVHDPath | Should -BeExactly $disk
        foreach ($line in $script:Run.Commands) {
            $tree = Get-HVCommandTree -Text $line
            $tree.Errors.Count | Should -Be 0 -Because $line
            if (-not $Plain) { @($tree.Strings | Where-Object { $_.Contains($Name) }).Count | Should -Be 0 -Because $line }
        }
        Get-HVUnsafeLines -Console $script:Run.Console | Should -Be @()
    }
}
