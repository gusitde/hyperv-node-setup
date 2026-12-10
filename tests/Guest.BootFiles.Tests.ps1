# Step 1.9 after a failure (VM/GuestImage.ps1). S-GUESTBOOT-1 and -2: a disk file that is large but holds no partition is an
# empty disk again, so that an installation that did not end is never shown as "the disk holds a system"; a VM that runs, a
# disk with partitions and a disk that cannot be opened are left as they were. S-GUESTBOOT-3 and -4: when the bcdboot of this
# server cannot write the boot files, the bcdboot of the image itself is run, and a failure names what each bcdboot said.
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
        $script:Ran = @(); $script:Lines = @(); $script:InImage = $true
        $script:Own = @{ Code = 193; Said = @('BFSVC: one line', 'BFSVC Error: the boot manager could not be checked! Error code = 0xc1',
                'Failure when attempting to copy boot files.') }
        $script:Image = @{ Code = 0; Said = @('Boot files successfully created.') }
        Mock Expand-WindowsImage { }
        Mock Write-Line { $script:Lines += "$Status $Text" }
        Mock Test-Path { $script:InImage } -ParameterFilter { "$LiteralPath" -eq $script:ImageBcd }
        Mock Invoke-BcdBoot {
            $script:Ran += , @("$Exe", ($With -join ' '))
            if ("$Exe" -eq $script:ImageBcd) { return $script:Image }
            return $script:Own
        }
    }

    It 'S-GUESTBOOT-3: the bcdboot of this server fails, that of the image works: the step goes on and says what failed' {
        { Copy-GuestImage -ImageFile 'X:\sources\install.wim' -Index 1 -Letters $script:Letters } | Should -Not -Throw
        $script:Ran.Count | Should -Be 2
        $script:Ran[0][0] | Should -BeLike $script:OwnBcd
        $script:Ran[0][0] | Should -Not -Be $script:ImageBcd
        $script:Ran[1][0] | Should -Be $script:ImageBcd
        $script:Ran[1][1] | Should -Be 'W:\Windows /s S: /f UEFI /v'
        @($script:Lines | Where-Object { $_ -match '^INFO The bcdboot of this server did not write the boot files \(it ended with 193: ' -and
                $_ -match 'Error code = 0xc1 \| Failure when attempting to copy boot files\.\)\. The bcdboot of the image itself is run now\.$'
            }).Count | Should -Be 1
        @($script:Lines | Where-Object { $_ -match 'BFSVC: one line' }).Count | Should -Be 0
        @($script:Lines | Where-Object { $_ -eq 'OK the boot files are written, with the bcdboot of the image itself' }).Count | Should -Be 1
    }

    It 'S-GUESTBOOT-4: both fail, or the image holds no bcdboot: what is thrown names each exit code and what each bcdboot said' {
        $script:Image = @{ Code = 5; Said = @('It said nothing of an err0r', 'and stopped') }
        $both = 'the boot files could not be written (bcdboot ended with 193): BFSVC Error: the boot manager could not be checked! ' +
            'Error code = 0xc1 | Failure when attempting to copy boot files.. The bcdboot of the image itself ended with 5: ' +
            'It said nothing of an err0r | and stopped'
        { Copy-GuestImage -ImageFile 'X:\sources\install.wim' -Index 1 -Letters $script:Letters } | Should -Throw -ExpectedMessage $both
        $script:InImage = $false; $script:Ran = @()
        $one = 'the boot files could not be written (bcdboot ended with 193): BFSVC Error: the boot manager could not be checked! ' +
            'Error code = 0xc1 | Failure when attempting to copy boot files.'
        { Copy-GuestImage -ImageFile 'X:\sources\install.wim' -Index 1 -Letters $script:Letters } | Should -Throw -ExpectedMessage $one
        $script:Ran.Count | Should -Be 1
    }

    It 'the bcdboot of this server works: the image''s own is not run, and nothing is said' {
        $script:Own = @{ Code = 0; Said = @('Boot files successfully created.') }
        Copy-GuestImage -ImageFile 'X:\sources\install.wim' -Index 1 -Letters $script:Letters
        $script:Ran.Count | Should -Be 1
        $script:Lines.Count | Should -Be 0
    }
}
