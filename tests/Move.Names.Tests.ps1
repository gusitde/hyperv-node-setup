# Phase 5, the names, ids and paths that come from outside (Move/Names.ps1), and the names of the VMs of Azure Local itself
# (Test-PlatformVMName, Scan/VMFacts.ps1). They decide where the files of a VM go, so a name that does not fit is never
# used: the folder is then the VM's id. ASCII only: a special character is built from its number.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Id = '6f1c2b3a-4d5e-4f60-8a7b-9c0d1e2f3a4b'
}
AfterAll { Restore-HVEnvironment }

Describe 'Test-MoveDeviceName' {
    It '<Name> is a device name of Windows: <Want>' -ForEach @(
        @{ Name = 'CON'; Want = $true }, @{ Name = 'con.txt'; Want = $true }, @{ Name = 'NUL'; Want = $true }, @{ Name = 'COM1'; Want = $true }
        @{ Name = 'LPT9.vhdx'; Want = $true }, @{ Name = 'AUX '; Want = $true }, @{ Name = 'COM0'; Want = $false }, @{ Name = 'CONSOLE'; Want = $false }
        @{ Name = 'APP-WEB01'; Want = $false }, @{ Name = ''; Want = $false }
    ) {
        Test-MoveDeviceName -Name $Name | Should -Be $Want
    }
}

Describe 'ConvertTo-MoveId and Test-MoveId' {
    It 'a GUID in any case and with braces gives the one form, lower case with hyphens' {
        ConvertTo-MoveId -Id '{6F1C2B3A-4D5E-4F60-8A7B-9C0D1E2F3A4B}' | Should -BeExactly $script:Id
        ConvertTo-MoveId -Id " $($script:Id) " | Should -BeExactly $script:Id
        Test-MoveId -Id $script:Id | Should -BeTrue
    }
    It 'a text that is no GUID gives an empty text' -ForEach @(@{ Text = 'not-a-guid' }, @{ Text = '' }, @{ Text = "$($script:Id)x" }) {
        ConvertTo-MoveId -Id $Text | Should -BeExactly ''
        Test-MoveId -Id $Text | Should -BeFalse
    }
}

Describe 'Get-MoveFolderName' {
    It 'a plain name is the folder name: <Name>' -ForEach @(@{ Name = 'APP-WEB01' }, @{ Name = 'db 02 (old)' }, @{ Name = 'a.b_c' }) {
        Get-MoveFolderName -Name $Name -Id $script:Id | Should -BeExactly $Name
    }
    It 'a hostile name gives the id: <Label>' -ForEach @(
        @{ Label = 'a command'; Name = "x'; Remove-Item C:\ -Recurse #" }, @{ Label = 'a parent path'; Name = '..\..' }
        @{ Label = 'a device name'; Name = 'CON' }, @{ Label = 'a device name with an extension'; Name = 'nul.vhdx' }
        @{ Label = 'a dot at the end'; Name = 'vm.' }, @{ Label = 'a space at the end'; Name = 'vm ' }, @{ Label = 'a dot first'; Name = '.vm' }
        @{ Label = 'a slash'; Name = 'a/b' }, @{ Label = 'a colon'; Name = 'C:x' }, @{ Label = 'an empty name'; Name = '' }
        @{ Label = '81 characters'; Name = ('a' * 81) }
    ) {
        Get-MoveFolderName -Name $Name -Id $script:Id | Should -BeExactly $script:Id
    }
    It 'a control character, a mark of direction, and a letter that is no ASCII letter give the id' {
        foreach ($code in 0x0D, 0x1B, 0x202E, 0x200B, 0x212A, 0x0130) {
            Get-MoveFolderName -Name ('vm' + [char]$code + 'x') -Id $script:Id | Should -BeExactly $script:Id
        }
    }
    It 'a name that does not fit and an id that is no GUID give an empty text' {
        Get-MoveFolderName -Name '..' -Id 'nope' | Should -BeExactly ''
    }
}

Describe 'Test-MoveFolderPath' {
    It 'a drive path with plain parts is taken: <Path>' -ForEach @(
        @{ Path = 'V:\Hyper-V\APP-WEB01' }, @{ Path = 'C:\ClusterStorage\Volume1\APP WEB' }, @{ Path = 'C:\ClusterStorage\Volume1\x\' }
    ) {
        Test-MoveFolderPath -Path $Path | Should -BeTrue
    }
    It 'a path that does not fit is refused: <Label>' -ForEach @(
        @{ Label = 'a drive alone'; Path = 'C:\' }, @{ Label = 'no drive'; Path = '\Hyper-V\x' }, @{ Label = 'a share'; Path = '\\srv\C$\x' }
        @{ Label = 'a parent part'; Path = 'V:\Hyper-V\..\Windows' }, @{ Label = 'a dot part'; Path = 'V:\.\x' }
        @{ Label = 'an empty part'; Path = 'V:\Hyper-V\\x' }, @{ Label = 'a device part'; Path = 'V:\Hyper-V\CON\x' }
        @{ Label = 'a part that ends in a dot'; Path = 'V:\Hyper-V\x.\y' }, @{ Label = 'a part that ends in a space'; Path = 'V:\Hyper-V\x \y' }
        @{ Label = 'a quote'; Path = 'V:\Hyper-V\"x' }, @{ Label = 'a pipe'; Path = 'V:\Hyper-V\x|y' }, @{ Label = 'a wildcard'; Path = 'V:\Hyper-V\*' }
        @{ Label = 'a forward slash'; Path = 'V:\Hyper-V/x' }, @{ Label = 'a second colon'; Path = 'V:\Hyper-V\x:y' }
        @{ Label = '241 characters'; Path = ('V:\' + ('a' * 238)) }, @{ Label = 'an empty text'; Path = '' }
    ) {
        Test-MoveFolderPath -Path $Path | Should -BeFalse
    }
    It 'a control character or a character that hides or reorders text is refused' {
        foreach ($code in 0x09, 0x0A, 0x7F, 0x85, 0x202E, 0x2066, 0xFEFF, 0x00AD) {
            Test-MoveFolderPath -Path ('V:\Hyper-V\a' + [char]$code + 'b') | Should -BeFalse
        }
    }
}

Describe 'Test-MoveFolderUnder and Get-MoveParentPath' {
    It 'a folder inside another, case ignored; the folder itself and a neighbour with the same start are not inside' {
        Test-MoveFolderUnder -Path 'V:\Hyper-V\APP' -Root 'v:\hyper-v' | Should -BeTrue
        Test-MoveFolderUnder -Path 'V:\Hyper-V\APP' -Root 'V:\Hyper-V\' | Should -BeTrue
        Test-MoveFolderUnder -Path 'V:\Hyper-V' -Root 'V:\Hyper-V' | Should -BeFalse
        Test-MoveFolderUnder -Path 'V:\Hyper-VX\APP' -Root 'V:\Hyper-V' | Should -BeFalse
        Test-MoveFolderUnder -Path 'V:\Hyper-V\APP' -Root '' | Should -BeFalse
    }
    It 'the folder above a path, by its text alone' {
        Get-MoveParentPath -Path 'X:\a\b' | Should -BeExactly 'X:\a'
        Get-MoveParentPath -Path 'X:\a\' | Should -BeExactly 'X:\'
        Get-MoveParentPath -Path '\\server\C$\a' | Should -BeExactly '\\server\C$'
        Get-MoveParentPath -Path '\\server\C$' | Should -BeExactly ''
        Get-MoveParentPath -Path 'X:' | Should -BeExactly ''
    }
}

Describe 'Get-MoveErrorLine, ConvertTo-MoveMac and Test-MoveComputer' {
    It 'the first line of an error, trimmed and cut at 300 characters' {
        Get-MoveErrorLine "  first line  `r`nsecond line" | Should -BeExactly 'first line'
        (Get-MoveErrorLine ('x' * 400)).Length | Should -Be 300
        $record = $null
        try { throw "from a throw`nmore" } catch { $record = $_ }
        Get-MoveErrorLine $record | Should -BeExactly 'from a throw'
    }
    It 'a MAC address in the one form: twelve hex digits in upper case, without separators' {
        ConvertTo-MoveMac -Mac '00-15-5d-0a-0b-0c' | Should -BeExactly '00155D0A0B0C'
        ConvertTo-MoveMac -Mac '00:15:5D:0A:0B:0C' | Should -BeExactly '00155D0A0B0C'
        ConvertTo-MoveMac -Mac '00155d0a0b0c' | Should -BeExactly '00155D0A0B0C'
    }
    It 'a short or full computer name is one; a name with a space, a quote or a path is not' {
        Test-MoveComputer -Name 'AZL-N1' | Should -BeTrue
        Test-MoveComputer -Name 'azl-n1.corp.example' | Should -BeTrue
        foreach ($bad in 'AZL N1', "AZL'N1", 'AZL\N1', '', '-AZL') { Test-MoveComputer -Name $bad | Should -BeFalse }
    }
}

Describe 'Test-MovePlatformSwitch and Test-MoveInfraPath' {
    It 'a switch of Azure Local itself: <Name> is <Want>' -ForEach @(
        @{ Name = 'AZSHCI_HOST-IMDS_DO_NOT_MODIFY'; Want = $true }, @{ Name = 'azshci_host-imds'; Want = $true }, @{ Name = 'x-DO_NOT_MODIFY'; Want = $true }
        @{ Name = 'Attestation switch'; Want = $true }, @{ Name = 'ConvergedSwitch(compute_management)'; Want = $false }, @{ Name = 'ExtSwitch'; Want = $false }
        @{ Name = ''; Want = $false }
    ) {
        Test-MovePlatformSwitch -Name $Name | Should -Be $Want
    }
    It 'a path on a volume of Azure Local itself: <Path> is <Want>' -ForEach @(
        @{ Path = 'C:\ClusterStorage\Infrastructure_1'; Want = $true }, @{ Path = 'C:\ClusterStorage\Infrastructure_1\arb\x.vhdx'; Want = $true }
        @{ Path = 'c:\clusterstorage\infrastructure_12\x'; Want = $true }, @{ Path = 'C:\ClusterStorage\Infrastructure_1x\y'; Want = $false }
        @{ Path = 'C:\ClusterStorage\UserStorage_1\Infrastructure_1'; Want = $false }, @{ Path = 'C:\ClusterStorage\Volume1\x'; Want = $false }
        @{ Path = '\\azl-n1\C$\ClusterStorage\Infrastructure_1\x'; Want = $false }
    ) {
        Test-MoveInfraPath -Path $Path | Should -Be $Want
    }
}

Describe 'Test-PlatformVMName: the VMs of Azure Local itself, known by their names' {
    It '<Name> is treated as a VM of Azure Local itself' -ForEach @(
        @{ Name = 'b67d7e3c201037ef0b2112df0457905679bd893c97e6e-control-plancmxhm-66d496b5' }
        @{ Name = 'c8bf39ad-67bd-4a7d-ac77-638be6eecf46-control-plane-0-d38498de' }
        @{ Name = 'my-cluster-control-plane-q9mbp-ae97a3e5' }, @{ Name = 'gpunodepool-md-58d9b96dd9-vsdbl' }
        @{ Name = '7aa9df718d1c5b5354c576d7238450ff1d8671d9bc296-control-plane-0-44134e1a' }, @{ Name = 'azl-old-arcbridge' }
        @{ Name = 'x-resource-bridge' }, @{ Name = 'aks-load-balancer-1' }, @{ Name = 'AKSHCI-host' }, @{ Name = 'srv-md-01-x' }
    ) {
        Test-PlatformVMName -Name $Name | Should -BeTrue
    }
    It '<Name> is not' -ForEach @(@{ Name = 'srv-md-01' }, @{ Name = 'APP-WEB01' }, @{ Name = 'abc123-web' }, @{ Name = 'deadbeef-vm' }) {
        Test-PlatformVMName -Name $Name | Should -BeFalse
    }
}
