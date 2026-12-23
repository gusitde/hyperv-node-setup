# What a task reads of a server while another window writes the same files: the number of the server and its note belong to one
# state of the parameters file (S-PARAM-31), and the record of the paused nodes is read whole (S-PARAM-30). The other window is a
# real one: a second session that holds the sign of the file and writes it (Helpers/Extra.OtherWindow.ps1). What two windows do
# when both write is in Chapter2.PlanAlone.Tests.ps1. No test reaches a real server or a real iDRAC. Fictional names only.
# ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    # The text that the file has after another window did this; the file itself is as before.
    function script:Get-ReadsText {
        param([scriptblock]$Did)
        $before = [System.IO.File]::ReadAllText($script:Path)
        & $Did
        $after = [System.IO.File]::ReadAllText($script:Path)
        [System.IO.File]::WriteAllText($script:Path, $before)
        return $after
    }
    # The other window comes at the moment that $script:Moment names: before or after the number of the server is read, or right
    # before the pauses of its old cluster are.
    function script:Install-ReadsMoments {
        $script:Number = ${function:Get-IdracServerNumber}
        $script:Pauses = ${function:Get-NewDrivesPauses}
        $script:Other = { if (-not $global:HVOther) { $global:HVOther = Start-HVOtherWaiter -Path $script:Path -Text $global:HVText } }
        Mock Get-IdracServerNumber {
            if ($script:Moment -eq 'before') { & $script:Other }
            $number = & $script:Number -Ctx $Ctx
            if ($script:Moment -eq 'after') { & $script:Other }
            return $number
        }
        Mock Get-NewDrivesPauses { & $script:Other; & $script:Pauses -Index $Index }
    }
}
AfterAll {
    $names = 'HVWho', 'HVIdrac', 'HVInstall', 'HVServers', 'HVServerReads', 'HVKnown', 'HVSwap', 'HVOther', 'HVText', 'HVReads'
    Remove-Variable -Name $names -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'A read of a server while another window writes the file' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVPlanFile -Servers 2
        Set-HVIdrac
        Install-HVIdracMocks
        Set-HVServers
        Install-HVServerMocks
        Set-HVInstall
        Install-HVInstallMocks
        $script:Path = Get-ChapterTwoParametersPath
        $script:ChapterTwoWait = 10
        $script:Mine = @{ Idrac = @{ Plan = @{ name = 'AZN-01'; serviceTag = 'ABC1231'; address = '10.10.50.11' }; Session = @{} }
            Install = @{ Media = @{}; Plan = @{ Name = 'AZN-01'; Tag = 'ABC1231' } } }
    }

    # Given the record of a paused node of an old cluster, and another window that writes the file of these records right now:
    # half of the text is in it, or none yet, or it begins between two looks of one task; When task 14.7 asks whose drives these
    # are, and when a write looks whether the file can be read; Then both wait until the other window is through, and find the
    # record; So that no drive is cleared without asking the old cluster, and nobody is told to move a good file aside; As measured
    # by the record and by the doubt.
    It 'S-PARAM-30: a read of the paused nodes waits for the window that writes them' {
        Save-ChapterTwoParameters -Sections ([ordered]@{ prepare = [ordered]@{ namesToday = [ordered]@{ '1' = 'OLD-N1' } } })
        Set-HVNewPaused
        $path = Get-ChapterTwoDrainRecordPath
        $whole = [System.IO.File]::ReadAllText($path)
        foreach ($length in [int]($whole.Length / 2), 0) {
            foreach ($look in { (Get-NewDrivesPauses -Index '1').Node }, { "doubt: $(Get-ChapterTwoDrainFileDoubt)" }) {
                [System.IO.File]::WriteAllText($path, $whole.Substring(0, $length))
                $global:HVOther = Start-HVOtherWriter -Path $path -Text $whole
                $said = & $look
                Stop-HVOtherWriter
                $said | Should -BeIn 'OLD-N1', 'doubt: ' -Because "the other window had written $length signs: $look"
            }
        }
        $script:Doubt = ${function:Get-ChapterTwoDrainFileDoubt}
        $global:HVText = $whole
        Mock Get-ChapterTwoDrainFileDoubt {
            $said = & $script:Doubt
            [System.IO.File]::WriteAllText((Get-ChapterTwoDrainRecordPath), $global:HVText.Substring(0, 40))
            $global:HVOther = Start-HVOtherWriter -Path (Get-ChapterTwoDrainRecordPath) -Text $global:HVText
            return $said
        }
        $between = "$((Get-NewDrivesPauses -Index '1').Node)"
        Stop-HVOtherWriter
        $between | Should -Be 'OLD-N1' -Because 'the other window began to write after the look for a doubt'
    }

    # Given two servers with their notes, and another window in which they change places: it writes its plan right before or right
    # after the number of a server is read, or before the pauses of its old cluster are; When a task reads the name of today of
    # ABC1231 (14.3, 14.7), its boot mirror (14.4), that an install began or ended on it (14.3, 14.5), or what was read of it before
    # it was switched off (14.5); Then the other window waits until the number and the note are read, the note is the one of
    # ABC1231, and the plan of the other window is there after that; So that task 14.7 asks the right old cluster, task 14.3
    # switches no other server off hard, and nobody confirms an install with what was read of another server; As measured by what
    # each read gives and by the list of the servers after it.
    It 'S-PARAM-31: the number of a server and its note are read from one state of the file' {
        $hour = "$([DateTime]::UtcNow.AddHours(-1).ToString('yyyy-MM-dd HH:mm')) UTC"
        $one = [ordered]@{ '1' = $hour }
        $notes = [ordered]@{ prepare = [ordered]@{ namesToday = [ordered]@{ '1' = 'OLD-N1'; '2' = 'OLD-N2' } }
            install = [ordered]@{ bootDisks = [ordered]@{ '1' = 5; '2' = 3 }; readBefore = [ordered]@{ '1' = 'OLD-N1'; '2' = 'OLD-N2' }
                started = $one; done = $one } }
        Save-ChapterTwoParameters -Sections $notes
        Set-HVNewPaused
        $before = [System.IO.File]::ReadAllText($script:Path)
        $swapped = Get-ReadsText { Set-HVOtherWindow -Numbers 2, 1 }
        Install-ReadsMoments
        Mock Get-ChapterTwoServerFacts { @{ Tag = 'ABC1231'; Asked = $Server } }
        Mock Get-ServerStop { '' }
        Mock Get-ChapterTwoServerBootDisk { 5 }
        Mock Test-InstallAnswers { $true }
        Mock Read-Answer { '' }
        Mock Save-ChapterTwoScreen { $false }
        Mock Get-ChapterTwoServerPower { 'Off' }
        Mock Get-NewDrivesOldCluster { @{ Name = "$($Pause.Cluster)"; Node = "$($Pause.Node)"; Volumes = 1; Bad = '' } }
        Mock Get-InstallDoneReason { '' } -ParameterFilter { $Ctx.Open }
        $script:Head = @{ Data = @{}; What = @(); Ask = ''; Word = ''; Hint = '' }
        $reads = [ordered]@{ 'OLD-N1' = { (Get-InstallServerNow -Ctx $script:Mine).Name }; '5' = { Read-InstallBootDisk -Ctx $script:Mine }
            'True' = { Set-InstallShutBlind -Ctx $script:Mine -Step $script:Head; $script:Head.Data.Force }
            "AZN-01 was installed by this wizard ($hour), and its new system answers at 10.10.50.11" = { Get-InstallDoneReason -Ctx $script:Mine }
            'Before it was switched off, its system was read as OLD-N1: ' = {
                $script:Head.What = @()
                $null = Set-InstallRunPlan -Ctx ($script:Mine + @{ Open = $true }) -Step $script:Head
                $script:Head.What -join ' '
            }
            'These drives were the share of OLD-N1 in the storage of the cluster AZL-OLD. Read now,' = { @(Get-NewDrivesOldLines -Ctx $script:Mine)[0] } }
        foreach ($script:Moment in 'before', 'after', 'pauses') {
            foreach ($want in $reads.Keys) {
                if ($script:Moment -eq 'pauses' -and $want -notlike 'These drives*') { continue }
                [System.IO.File]::WriteAllText($script:Path, $before)
                $global:HVText = $swapped
                $global:HVOther = $null
                $said = "$(& $reads[$want])"
                Stop-HVOtherWriter
                $said | Should -BeLike "$want*" -Because "the other window came at this moment: $($script:Moment)"
                (@((Read-ChapterTwoParameters).servers.serviceTag) -join ',') | Should -Be 'ABC1232,ABC1231' -Because "it has written: $want"
            }
        }
    }
}
