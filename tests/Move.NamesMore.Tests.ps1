# Phase 5, the names, ids and paths that come from outside (Move/Names.ps1) beyond Move.Names.Tests.ps1: the edges of each rule (the
# lengths, the first and the last character, the device names with and without an extension), a path from the record under a root,
# and what the folder name of a VM is when its name is hostile. ASCII only: a special character is built from its number.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Id = '6f1c2b3a-4d5e-4f60-8a7b-9c0d1e2f3a4b'
}
AfterAll { Restore-HVEnvironment }

Describe 'Get-MoveFolderName: the edges' {
    It 'exactly 80 characters is a folder name; 81 is not; one character is' {
        Get-MoveFolderName -Name ('a' * 80) -Id $script:Id | Should -BeExactly ('a' * 80)
        Get-MoveFolderName -Name ('a' * 81) -Id $script:Id | Should -BeExactly $script:Id
        Get-MoveFolderName -Name 'a' -Id $script:Id | Should -BeExactly 'a'
        Get-MoveFolderName -Name '7' -Id $script:Id | Should -BeExactly '7'
    }
    It 'the first character must be a letter or a digit: <Name> gives the id' -ForEach @(
        @{ Name = '-vm' }, @{ Name = '_vm' }, @{ Name = '(vm)' }, @{ Name = ' vm' }
    ) {
        Get-MoveFolderName -Name $Name -Id $script:Id | Should -BeExactly $script:Id
    }
    It 'a device name is the id, with or without an extension, in any case, with a space before the dot: <Name>' -ForEach @(
        @{ Name = 'con' }, @{ Name = 'Prn' }, @{ Name = 'AUX.txt' }, @{ Name = 'nul.tar.gz' }, @{ Name = 'COM9' }, @{ Name = 'lpt1.vhdx' },
        @{ Name = 'COM1 .x' }
    ) {
        Get-MoveFolderName -Name $Name -Id $script:Id | Should -BeExactly $script:Id
    }
    It 'a name that only starts like a device name is a name: <Name>' -ForEach @(
        @{ Name = 'CONSOLE' }, @{ Name = 'com10' }, @{ Name = 'LPT0' }, @{ Name = 'auxiliary' }, @{ Name = 'NULL' }, @{ Name = 'PRNT' }
    ) {
        Get-MoveFolderName -Name $Name -Id $script:Id | Should -BeExactly $Name
    }
    It 'spaces inside a name are kept; characters of other scripts, a currency sign and a dollar sign are not' {
        Get-MoveFolderName -Name 'a  b' -Id $script:Id | Should -BeExactly 'a  b'
        foreach ($text in ('vm' + [char]0xE9), ('vm' + [char]0x20AC), 'vm$', 'vm&x', 'vm,x', 'vm;x', "vm'x", 'vm`x', 'vm%x', 'vm@x', 'vm#x') {
            Get-MoveFolderName -Name $text -Id $script:Id | Should -BeExactly $script:Id -Because $text
        }
    }
    It 'the id comes back in the one form (lower case, hyphens) whatever form it came in' {
        Get-MoveFolderName -Name 'CON' -Id '{6F1C2B3A-4D5E-4F60-8A7B-9C0D1E2F3A4B}' | Should -BeExactly $script:Id
        Get-MoveFolderName -Name 'CON' -Id '6f1c2b3a4d5e4f608a7b9c0d1e2f3a4b' | Should -BeExactly $script:Id
    }
}

Describe 'Test-MoveFolderPath, Test-MoveFolderUnder and Get-MoveParentPath: the edges' {
    It 'the longest path that is taken has 240 characters; the drive letter may be lower case; a folder with a space inside is fine' {
        Test-MoveFolderPath -Path ('V:\' + ('a' * 237)) | Should -BeTrue
        Test-MoveFolderPath -Path 'v:\hyper-v\x' | Should -BeTrue
        Test-MoveFolderPath -Path 'V:\Hyper-V\New folder (2)\x_y.z' | Should -BeTrue
    }
    It 'a path that is not a plain drive path is refused: <Label>' -ForEach @(
        @{ Label = 'a long path prefix'; Path = '\\?\C:\x' }, @{ Label = 'a drive without a slash'; Path = 'C:x' }
        @{ Label = 'a stream name'; Path = 'C:\x:stream' }, @{ Label = 'a digit as the drive'; Path = '1:\x' }
        @{ Label = 'a space at the end of the path'; Path = 'C:\x\y ' }, @{ Label = 'a dot at the end of the path'; Path = 'C:\x\y.' }
        @{ Label = 'a device with an extension'; Path = 'C:\x\nul.vhdx' }, @{ Label = 'a question mark'; Path = 'C:\x\y?' }
        @{ Label = 'an angle bracket'; Path = 'C:\x\<y>' }, @{ Label = 'a tilde-dot part'; Path = 'C:\x\..' }
    ) {
        Test-MoveFolderPath -Path $Path | Should -BeFalse
    }
    It 'a path that rests on a letter that is no ASCII letter, or that carries a mark that reorders text, is refused' {
        Test-MoveFolderPath -Path ('C:\x' + [char]0x202E + 'y') | Should -BeFalse
        Test-MoveFolderPath -Path ([string][char]0x0410 + ':\x') | Should -BeFalse
    }
    It 'Test-MoveFolderUnder: a root with several levels, case ignored, and a path that only shares the start of the last part is not under it' {
        Test-MoveFolderUnder -Path 'C:\ClusterStorage\Volume1\a\b' -Root 'c:\clusterstorage\volume1' | Should -BeTrue
        Test-MoveFolderUnder -Path 'C:\ClusterStorage\Volume10\a' -Root 'C:\ClusterStorage\Volume1' | Should -BeFalse
        Test-MoveFolderUnder -Path 'C:\ClusterStorage\Volume1\' -Root 'C:\ClusterStorage\Volume1' | Should -BeFalse
        Test-MoveFolderUnder -Path 'D:\ClusterStorage\Volume1\a' -Root 'C:\ClusterStorage\Volume1' | Should -BeFalse
    }
    It 'Get-MoveParentPath: a drive alone and an empty text have no folder above them; the parent of a folder on the drive is the drive' {
        Get-MoveParentPath -Path 'C:\' | Should -BeExactly ''
        Get-MoveParentPath -Path '' | Should -BeExactly ''
        Get-MoveParentPath -Path 'C:\a' | Should -BeExactly 'C:\'
        Get-MoveParentPath -Path 'C:\a\b\c\' | Should -BeExactly 'C:\a\b'
    }
}

Describe 'The small readers: ids, MAC addresses, errors, switches and volumes' {
    It 'ConvertTo-MoveMac: a text that is no MAC comes back in upper case; nothing gives nothing' {
        ConvertTo-MoveMac -Mac 'not a mac' | Should -BeExactly 'NOT A MAC'
        ConvertTo-MoveMac -Mac '' | Should -BeExactly ''
        ConvertTo-MoveMac -Mac $null | Should -BeExactly ''
    }
    It 'Get-MoveErrorLine: nothing gives an empty line; a text of exactly 300 characters is kept whole; a line break of either kind ends the line' {
        Get-MoveErrorLine -Problem $null | Should -BeExactly ''
        (Get-MoveErrorLine ('x' * 300)).Length | Should -Be 300
        Get-MoveErrorLine "one`ntwo" | Should -BeExactly 'one'
        Get-MoveErrorLine "one`r`ntwo" | Should -BeExactly 'one'
    }
    It 'Test-MoveId: braces and upper case are fine, a GUID with a character too many or too few is not' {
        Test-MoveId -Id '{6F1C2B3A-4D5E-4F60-8A7B-9C0D1E2F3A4B}' | Should -BeTrue
        Test-MoveId -Id ($script:Id + '0') | Should -BeFalse
        Test-MoveId -Id $script:Id.Substring(1) | Should -BeFalse
    }
    It 'Test-MovePlatformSwitch: the words anywhere in the name, in any case; another switch is not one' {
        Test-MovePlatformSwitch -Name 'prefix-imds-suffix' | Should -BeTrue
        Test-MovePlatformSwitch -Name 'xx do_not_modify' | Should -BeTrue
        Test-MovePlatformSwitch -Name 'ATTESTATION' | Should -BeTrue
        Test-MovePlatformSwitch -Name 'Management' | Should -BeFalse
        Test-MovePlatformSwitch -Name $null | Should -BeFalse
    }
    It 'Test-MoveInfraPath: another drive, a trailing backslash and a longer number are all Azure Local own volume; a name without a number is not' {
        Test-MoveInfraPath -Path 'D:\ClusterStorage\Infrastructure_3' | Should -BeTrue
        Test-MoveInfraPath -Path 'C:\ClusterStorage\Infrastructure_1\' | Should -BeTrue
        Test-MoveInfraPath -Path 'C:\ClusterStorage\Infrastructure_123\a' | Should -BeTrue
        Test-MoveInfraPath -Path 'C:\ClusterStorage\Infrastructure_' | Should -BeFalse
        Test-MoveInfraPath -Path 'C:\ClusterStorage\Infrastructure' | Should -BeFalse
        Test-MoveInfraPath -Path '' | Should -BeFalse
    }
    It 'Test-PlatformVMName: 20 hex digits and a hyphen at the start name a VM of Azure Local itself, 19 do not; -md- needs two more parts' {
        Test-PlatformVMName -Name ('a1' * 10 + '-x') | Should -BeTrue
        Test-PlatformVMName -Name ('a1' * 9 + 'a' + '-x') | Should -BeFalse
        Test-PlatformVMName -Name 'pool-md-ab12-cd34' | Should -BeTrue
        Test-PlatformVMName -Name 'pool-md-ab12' | Should -BeFalse
        Test-PlatformVMName -Name 'ARCBRIDGE-1' | Should -BeTrue
    }
}
