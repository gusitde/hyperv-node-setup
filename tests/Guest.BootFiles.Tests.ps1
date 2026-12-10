# Step 1.9 after a failure (VM/GuestImage.ps1). S-GUESTBOOT-1 and -2: a disk file that is large but holds no partition is an
# empty disk again, so that an installation that did not end is never shown as "the disk holds a system"; a VM that runs, a
# disk with partitions and a disk that cannot be opened are left as they were. S-GUESTBOOT-3 to -6: the boot files are written
# as for the disk of another computer (/offline) where the bcdboot of this server knows that, then with the bcdboot of this
# server as it is, then with a copy of the bcdboot of the image; a failure names every way and what bcdboot said.
# Fictional names only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    function global:Get-Disk { [CmdletBinding()] param([Parameter(ValueFromPipeline = $true)]$InputObject, $Number) process { } }
    function global:Mount-VHD { [CmdletBinding()] param($Path, [switch]$ReadOnly, [switch]$NoDriveLetter, [switch]$Passthru) }
    function global:Dismount-VHD { [CmdletBinding()] param($Path) }
    function global:Expand-WindowsImage { [CmdletBinding()] param($ImagePath, $Index, $ApplyPath) }
    $script:Vhd = 'D:\Hyper-V\TESTVM\Virtual Hard Disks\TESTVM.vhdx'
    $script:Cfg = @{ VMName = 'TESTVM'; VMInstallOS = $true; GuestOS = 'Windows' }
    $script:Letters = @{ Windows = 'W'; System = 'S' }
    $script:OwnBcd = '*\System32\bcdboot.exe'
    $script:ImageBcd = 'W:\Windows\System32\bcdboot.exe'
}
AfterAll {
    . (Join-Path $PSScriptRoot 'Helpers/Stubs.Storage.ps1')
    Restore-HVEnvironment
}

Describe 'Step 1.9: is the disk of the test VM empty?' {
    BeforeEach {
        $script:State = 'Off'; $script:Bytes = [int64]9GB; $script:Style = 'RAW'; $script:MountFails = $false
        Mock Get-VMHardDiskDrive { [pscustomobject]@{ Path = $script:Vhd } }
        Mock Get-VHD { [pscustomobject]@{ FileSize = $script:Bytes } }
        Mock Get-VM { [pscustomobject]@{ Name = 'TESTVM'; State = $script:State } }
        Mock Mount-VHD { if ($script:MountFails) { throw 'the file is in use' }; [pscustomobject]@{ Path = $script:Vhd } }
        Mock Get-Disk { [pscustomobject]@{ Number = 7; PartitionStyle = $script:Style } }
        Mock Dismount-VHD { }
    }

    It 'S-GUESTBOOT-1: a large disk file without a partition, on a VM that is off, is empty: step 1.9 is due again' {
        Test-GuestInstallDue -Cfg $script:Cfg -VmExists $true | Should -BeTrue
        Should -Invoke Mount-VHD -Times 1 -Exactly -ParameterFilter { $ReadOnly -and $NoDriveLetter -and "$Path" -eq $script:Vhd }
        Should -Invoke Dismount-VHD -Times 1 -Exactly -ParameterFilter { "$Path" -eq $script:Vhd }
    }

    It 'S-GUESTBOOT-2: a VM that runs, a disk with partitions and a disk that cannot be opened are not empty' {
        $script:State = 'Running'
        Test-GuestInstallDue -Cfg $script:Cfg -VmExists $true | Should -BeFalse
        Should -Invoke Mount-VHD -Times 0 -Exactly
        $script:State = 'Off'; $script:Style = 'GPT'
        Test-GuestInstallDue -Cfg $script:Cfg -VmExists $true | Should -BeFalse
        Should -Invoke Dismount-VHD -Times 1 -Exactly
        $script:MountFails = $true
        Test-GuestInstallDue -Cfg $script:Cfg -VmExists $true | Should -BeFalse
        Should -Invoke Dismount-VHD -Times 1 -Exactly
        $script:Bytes = [int64]4MB
        Test-GuestInstallDue -Cfg $script:Cfg -VmExists $true | Should -BeTrue
        Should -Invoke Mount-VHD -Times 2 -Exactly
    }
}

Describe 'Step 1.9: the boot files' {
    BeforeEach {
        $script:Ran = @(); $script:Lines = @(); $script:InImage = $true; $script:Removed = @()
        $script:Help = @('Bcdboot - Bcd boot file creation and repair tool.', '/v         Enables verbose mode.',
            '/offline   Forces boot file servicing to be handled in an offline manner. Boot')
        $script:Bad = @{ Code = 193; Said = @('BFSVC: one line', 'BFSVC Error: the boot manager could not be checked! Error code = 0xc1',
                'BfspCopyFile(a, b) failed! (Attempt 60 of 60) Last Error = 0x3', 'Failure when attempting to copy boot files.') }
        $script:Good = @{ Code = 0; Said = @('Boot files successfully created.') }
        $script:Offline = $script:Good; $script:Plain = $script:Good; $script:Image = $script:Good
        Mock Expand-WindowsImage { }
        Mock Write-Line { $script:Lines += "$Status $Text" }
        Mock Test-Path { $script:InImage } -ParameterFilter { "$LiteralPath" -eq $script:ImageBcd }
        Mock Copy-GuestBcdBoot { 'T:\hvnode-bcdboot-0001\bcdboot.exe' }
        Mock Remove-Item { $script:Removed += "$LiteralPath" } -ParameterFilter { "$LiteralPath" -like 'T:\hvnode-bcdboot-*' }
        Mock Invoke-BcdBoot {
            if (($With -join ' ') -eq '/?') { return @{ Code = 87; Said = $script:Help } }
            $script:Ran += , @("$Exe", ($With -join ' '))
            if ("$Exe" -like 'T:\*') { return $script:Image }
            if ($With -contains '/offline') { return $script:Offline }
            return $script:Plain
        }
        $script:Why = 'BFSVC Error: the boot manager could not be checked! Error code = 0xc1 | Failure when attempting to copy boot files.'
    }

    It 'S-GUESTBOOT-3: a bcdboot that knows /offline writes the boot files as for the disk of another computer, and nothing is said' {
        Copy-GuestImage -ImageFile 'X:\sources\install.wim' -Index 1 -Letters $script:Letters
        $script:Ran.Count | Should -Be 1
        $script:Ran[0][0] | Should -BeLike $script:OwnBcd
        $script:Ran[0][1] | Should -Be 'W:\Windows /s S: /f UEFI /v /offline'
        $script:Lines.Count | Should -Be 0
        Should -Invoke Copy-GuestBcdBoot -Times 0 -Exactly
    }

    It 'S-GUESTBOOT-4: every way fails, or the image holds no bcdboot: what is thrown names each way, its exit code and what bcdboot said' {
        $script:Offline = $script:Bad; $script:Plain = $script:Bad
        $script:Image = @{ Code = 5; Said = @('It said nothing of an err0r', 'and stopped') }
        $two = "the boot files could not be written: with the bcdboot of this server and /offline bcdboot ended with 193 ($($script:Why)); " +
            "with the bcdboot of this server bcdboot ended with 193 ($($script:Why))"
        $all = "$two; with the bcdboot of the image itself bcdboot ended with 5 (It said nothing of an err0r | and stopped)"
        { Copy-GuestImage -ImageFile 'X:\sources\install.wim' -Index 1 -Letters $script:Letters } | Should -Throw -ExpectedMessage $all
        $script:Ran.Count | Should -Be 3
        $script:InImage = $false; $script:Ran = @()
        { Copy-GuestImage -ImageFile 'X:\sources\install.wim' -Index 1 -Letters $script:Letters } | Should -Throw -ExpectedMessage $two
        $script:Ran.Count | Should -Be 2
        @($script:Lines | Where-Object { $_ -match '^OK ' }).Count | Should -Be 0
    }

    It 'S-GUESTBOOT-5: both ways of this server fail and a copy of the bcdboot of the image works: the step goes on and says what failed' {
        $script:Offline = $script:Bad; $script:Plain = $script:Bad
        { Copy-GuestImage -ImageFile 'X:\sources\install.wim' -Index 1 -Letters $script:Letters } | Should -Not -Throw
        $script:Ran.Count | Should -Be 3
        $script:Ran[1][1] | Should -Be 'W:\Windows /s S: /f UEFI /v'
        $script:Ran[2][0] | Should -Be 'T:\hvnode-bcdboot-0001\bcdboot.exe'
        $script:Ran[2][0] | Should -Not -Be $script:ImageBcd
        $script:Ran[2][1] | Should -Be 'W:\Windows /s S: /f UEFI /v'
        Should -Invoke Copy-GuestBcdBoot -Times 1 -Exactly -ParameterFilter { "$From" -eq $script:ImageBcd }
        $script:Removed | Should -Be @('T:\hvnode-bcdboot-0001')
        $said = 'bcdboot ended with 193 (' + $script:Why + ').'
        $script:Lines[0] | Should -Be "INFO The boot files were not written with the bcdboot of this server and /offline $said"
        $script:Lines[1] | Should -Be "INFO The boot files were not written with the bcdboot of this server $said"
        $script:Lines[2] | Should -Be 'OK the boot files are written with the bcdboot of the image itself'
        @($script:Lines | Where-Object { $_ -match 'BFSVC: one line|Attempt 60 of 60' }).Count | Should -Be 0
    }

    It 'S-GUESTBOOT-6: a bcdboot whose help names no /offline is never run with it' {
        $script:Help = @('Bcdboot - Bcd boot file creation and repair tool.', '/v         Enables verbose mode.', 'see /offlinehelp')
        Copy-GuestImage -ImageFile 'X:\sources\install.wim' -Index 1 -Letters $script:Letters
        $script:Ran.Count | Should -Be 1
        $script:Ran[0][1] | Should -Be 'W:\Windows /s S: /f UEFI /v'
        $script:Lines.Count | Should -Be 0
    }
}
