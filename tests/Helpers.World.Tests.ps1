# The test helpers themselves: the stand-in server reacts to changes like a real one, the session switches work, and
# the counter of empty answers of the product is the one Reset-HV sets. Fictional names only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:RealReadAnswer = (Get-Command -Name Read-Answer -CommandType Function).ScriptBlock   # before any mock
}
AfterAll { Restore-HVEnvironment }

Describe 'The session: Reset-HV, answers and the counter of empty answers' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
    }

    It 'Reset-HV sets the counter of empty answers of the product (EmptyAnswers) to 0' {
        Set-HVEmptyAnswers 7
        Get-HVEmptyAnswers | Should -Be 7
        Reset-HV
        Get-HVEmptyAnswers | Should -Be 0
    }
    It 'the counter is the one the real Read-Answer counts in (Core/Console.ps1)' {
        Mock Read-Host { '' }
        foreach ($i in 1..3) { $null = & $script:RealReadAnswer 'prompt' }
        Get-HVEmptyAnswers | Should -Be 3
        Mock Read-Host { 'x' }
        $null = & $script:RealReadAnswer 'prompt'
        Get-HVEmptyAnswers | Should -Be 0
    }
    It 'Test-CanAsk follows HVCanAsk, and is false after 40 empty answers; Reset-HV makes it true again' {
        Test-CanAsk | Should -BeTrue
        Set-HVCanAsk $false
        Test-CanAsk | Should -BeFalse
        Reset-HV
        Set-HVEmptyAnswers 40
        Test-CanAsk | Should -BeFalse
        Reset-HV
        Test-CanAsk | Should -BeTrue
    }
    It 'the Read-Answer mock counts empty answers like the real one: 40 empty answers in a row and nobody is there' {
        foreach ($i in 1..40) { $null = Read-Answer 'p' }
        Get-HVEmptyAnswers | Should -Be 40
        Test-CanAsk | Should -BeFalse
    }
    It 'a typed answer resets the count, the queue comes before the default answer' {
        Set-HVAnswers @('one')
        Set-HVDefaultAnswer 'dflt'
        Read-Answer 'p' | Should -Be 'one'
        Read-Answer 'p' | Should -Be 'dflt'
        $global:HVPrompts.Count | Should -Be 2
    }
    It 'Get-PhaseStatePath and the answers file point into the temp folder that Reset-HV renews' {
        $first = Get-PhaseStatePath
        $first | Should -BeLike "$global:HVTempFolder*"
        Get-AnswersPath | Should -BeLike "$global:HVTempFolder*"
        Reset-HV
        Get-PhaseStatePath | Should -Not -Be $first
        Test-Path -LiteralPath (Split-Path -Parent $first) | Should -BeFalse -Because 'the old folder is removed'
    }
    It 'the host is named HV-NODE-01' {
        $env:COMPUTERNAME | Should -Be 'HV-NODE-01'
    }
    It '$PSBoundParameters is empty inside a Mock: a mock must test its own parameter for $null' {
        Mock Get-Disk { @($PSBoundParameters.Keys).Count }
        Get-Disk -Number 1 | Should -Be 0
    }
}

Describe 'The world reacts to the storage commands' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
    }

    It 'Initialize-Disk makes the disk GPT' {
        Initialize-Disk -Number 1 -PartitionStyle GPT
        (Get-Disk -Number 1).PartitionStyle | Should -Be 'GPT'
        (Get-Disk -Number 0).PartitionStyle | Should -Be 'GPT'
    }
    It 'New-Partition makes the partition on the disk, with its letter and no volume yet' {
        $p = New-Partition -DiskNumber 1 -UseMaximumSize -DriveLetter 'V'
        $p.DriveLetter | Should -Be 'V'
        @(Get-Partition -DiskNumber 1).Count | Should -Be 1
        (Get-Partition -DriveLetter 'V').DiskNumber | Should -Be 1
        Get-Volume -DriveLetter 'V' | Should -BeNullOrEmpty
    }
    It 'Format-Volume makes the volume NTFS with the label given, as big as the disk' {
        $p = New-Partition -DiskNumber 1 -UseMaximumSize -DriveLetter 'V'
        Format-Volume -Partition $p -FileSystem NTFS -AllocationUnitSize 65536 -NewFileSystemLabel 'HyperV-Data'
        $v = Get-Volume -DriveLetter 'V'
        $v.FileSystem | Should -Be 'NTFS'
        $v.FileSystemLabel | Should -Be 'HyperV-Data'
        $v.Size | Should -Be (Get-Disk -Number 1).Size
        $v.SizeRemaining | Should -BeGreaterThan 0
    }
    It 'the world flag FormatFails makes the next formats fail and leaves no volume' {
        $global:HVWorld.FormatFails = 1
        $p = New-Partition -DiskNumber 1 -UseMaximumSize -DriveLetter 'V'
        { Format-Volume -Partition $p -FileSystem NTFS -NewFileSystemLabel 'x' } | Should -Throw '*No MSFT_Volume*'
        Get-Volume -DriveLetter 'V' | Should -BeNullOrEmpty
        Format-Volume -Partition $p -FileSystem NTFS -NewFileSystemLabel 'x'
        (Get-Volume -DriveLetter 'V').FileSystemLabel | Should -Be 'x'
    }
    It 'Set-Partition -NewDriveLetter moves the volume and the letter' {
        $null = Add-HVPart -W $global:HVWorld -Disk 1 -Num 2 -Letter 'D' -Label 'Old'
        Set-Partition -DiskNumber 1 -PartitionNumber 2 -NewDriveLetter 'V'
        Get-Volume -DriveLetter 'D' | Should -BeNullOrEmpty
        (Get-Volume -DriveLetter 'V').FileSystemLabel | Should -Be 'Old'
        (Get-Partition -DriveLetter 'V').DiskNumber | Should -Be 1
        $global:HVWorld.SetPartitionArgs | Should -Be '1/2/V'
    }
    It 'Set-Partition on a volume without a letter gives it the letter' {
        $null = Add-HVPart -W $global:HVWorld -Disk 1 -Num 3 -Label 'NoLetter'
        Set-Partition -DiskNumber 1 -PartitionNumber 3 -NewDriveLetter 'V'
        (Get-Volume -DriveLetter 'V').FileSystemLabel | Should -Be 'NoLetter'
    }
}

Describe 'The world reacts to the role, the VM and the network commands' {
    BeforeEach {
        Reset-HV -Kind 'blank'
        Install-HVMocks
    }

    It 'Install-WindowsFeature with RestartNeeded Yes: the feature is InstallPending and the hypervisor is not there' {
        $r = Install-WindowsFeature -Name Hyper-V -IncludeManagementTools
        $r.RestartNeeded | Should -Be 'Yes'
        (Get-WindowsFeature -Name Hyper-V).InstallState | Should -Be 'InstallPending'
        Get-HyperVRoleState | Should -Be 'RestartPending'
    }
    It 'Install-WindowsFeature with RestartNeeded No: the role is installed and the hypervisor is there' {
        $global:HVWorld.RestartNeeded = 'No'
        $null = Install-WindowsFeature -Name Hyper-V -IncludeManagementTools
        Get-HyperVRoleState | Should -Be 'Running'
    }
    It 'Install-WindowsFeature Hyper-V-PowerShell changes nothing but the call log' {
        $null = Install-WindowsFeature -Name Hyper-V-PowerShell
        $global:HVWorld.FeatureState | Should -Be 'Available'
        Get-HVCallCount 'Install-WindowsFeature' | Should -Be 1
    }
    It 'New-VMSwitch records the descriptions of the named adapters, with a host card that has a DeviceID' {
        New-VMSwitch -Name 'ExtSwitch' -NetAdapterName @('Port1') -AllowManagementOS $true
        (Get-VMSwitch -Name 'ExtSwitch').NetAdapterInterfaceDescriptions | Should -Be @('Intel X710 #1')
        $card = Get-NetAdapter | Where-Object Name -eq 'vEthernet (ExtSwitch)'
        $card.DeviceID | Should -Not -BeNullOrEmpty
    }
    It 'Add-VMNetworkAdapter -PassThru returns a card whose DeviceId is the DeviceID of the new virtual adapter' {
        $made = Add-VMNetworkAdapter -ManagementOS -Name 'Port2' -SwitchName 'ExtSwitch' -PassThru
        $card = Get-NetAdapter -IncludeHidden | Where-Object Name -eq 'vEthernet (Port2)'
        $made.DeviceId | Should -Not -BeNullOrEmpty
        $card.DeviceID | Should -Be $made.DeviceId
    }
    It 'the world flag NoExtraCard: the host card does not appear' {
        $global:HVWorld.NoExtraCard = $true
        $made = Add-VMNetworkAdapter -ManagementOS -Name 'Port2' -SwitchName 'ExtSwitch' -PassThru
        $made.DeviceId | Should -Not -BeNullOrEmpty
        @(Get-NetAdapter | Where-Object Name -eq 'vEthernet (Port2)').Count | Should -Be 0
    }
    It 'the team mapping is recorded, the gateway is down while the card is tied to GwDownOnPort, and the flag TeamMapFails makes Set throw' {
        $global:HVWorld.GwDownOnPort = 'Port2'
        Test-Connection -ComputerName '10.10.50.1' -Quiet | Should -BeTrue
        Set-VMNetworkAdapterTeamMapping -ManagementOS -VMNetworkAdapterName 'ExtSwitch' -PhysicalNetAdapterName 'Port2'
        Test-Connection -ComputerName '10.10.50.1' -Quiet | Should -BeFalse
        Remove-VMNetworkAdapterTeamMapping -ManagementOS -VMNetworkAdapterName 'ExtSwitch'
        Test-Connection -ComputerName '10.10.50.1' -Quiet | Should -BeTrue
        $global:HVWorld.TeamMapFails = $true
        { Set-VMNetworkAdapterTeamMapping -ManagementOS -VMNetworkAdapterName 'ExtSwitch' -PhysicalNetAdapterName 'Port1' } | Should -Throw
    }
    It 'the two team mapping commands are not changing commands' {
        $global:HVChangingCmdlets | Should -Not -Contain 'Set-VMNetworkAdapterTeamMapping'
        $global:HVChangingCmdlets | Should -Not -Contain 'Remove-VMNetworkAdapterTeamMapping'
    }
    It 'New-VM records the generation and the version, Copy-IsoToDataVolume the copy, and Get-FileSize answers under V:\ISO' {
        Get-FileSize -Path 'V:\ISO\a.iso' | Should -Be -1
        $null = Copy-IsoToDataVolume -Cfg (New-HVCfg) -Source '/x/a.iso'
        Get-FileSize -Path 'V:\ISO\a.iso' | Should -BeGreaterThan 0
        New-VM -Name 'VM01' -Generation 2 -Version '10.0' -Path 'V:\Hyper-V' -NewVHDPath 'V:\Hyper-V\VM01\VM01.vhdx' -SwitchName 'ExtSwitch'
        (Get-VM -Name 'VM01').Generation | Should -Be 2
        (Get-VM -Name 'VM01').Version | Should -Be '10.0'
    }
    It 'Set-VMFirmware -FirstBootDevice is recorded and Get-VMFirmware gives it back first; the disk is first until then' {
        New-VM -Name 'VM01' -Generation 2 -Version '10.0' -Path 'V:\Hyper-V' -NewVHDPath 'V:\Hyper-V\VM01\VM01.vhdx' -SwitchName 'ExtSwitch'
        (Get-VMFirmware -VMName 'VM01').BootOrder[0].Device.Path | Should -Be 'V:\Hyper-V\VM01\VM01.vhdx'
        $dvd = [pscustomobject]@{ Path = 'V:\ISO\a.iso' }
        Set-VMFirmware -VMName 'VM01' -FirstBootDevice $dvd
        (Get-VMFirmware -VMName 'VM01').BootOrder[0].Device.Path | Should -Be 'V:\ISO\a.iso'
    }
    It 'Test-HVCallOrder tells whether the calls came in the order of a chain' {
        Add-HVCall 'A'; Add-HVCall 'B'; Add-HVCall 'C'
        Test-HVCallOrder @('A', 'C') | Should -BeTrue
        Test-HVCallOrder @('C', 'A') | Should -BeFalse
        Test-HVCallOrder @('A', 'Z') | Should -BeFalse
    }
}
