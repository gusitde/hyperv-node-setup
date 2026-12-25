# Step 16 of chapter 2 in a run that one yes covers: what a night can bring (S-ONEYES-8 to -12, S-ACROSS-144, -145; Across/OneYes.ps1, VmNet.ps1). The
# stand-ins: Helpers/Extra.Across.ps1, Extra.AcrossCut.ps1 and Extra.AcrossYes.ps1. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
}
AfterAll {
    Remove-Variable -Name 'HVAcross' -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 16: one yes, and what a night can bring' {
    BeforeEach { Reset-HVYesWorld }

    # Given a production VM that an earlier run took down before it was cut off; When it moves under the one yes; Then it is started after its move, for
    # it was not off on purpose; So that it does not stay off for the days of the run; As measured by its state.
    It 'S-ONEYES-8: a VM that an earlier run left off is started after its move' {
        $good = @(Get-HVAcrossRecord)
        Set-HVAcrossCutOff -NoFiles
        Save-HVAcrossMoves -Moves (@($good) + @(New-HVAcrossStarted))
        $null = Invoke-HVAcrossRun -Answers 'n', 'y', 'yes'
        Get-HVYesPlaces | Should -Be 'APP-VM-01 AZN-01 Running, APP-VM-02 AZN-01 Off, APP-VM-03 AZN-01 Running' -Because (Get-HVAcrossText)
        @($global:HVPrompts).Count | Should -Be 3 -Because "the first one is asked before the marking: $($global:HVPrompts -join ' / ')"
    }

    # Given the same VM, and a part of its copy that still lies at its new place, so that its check stops it; When the run comes to it; Then it is started
    # again where it is, its line says so, and the next VM moves; So that a VM which an earlier run took down does not stay off for days because it
    # cannot move; As measured by the orders to start and the line.
    It 'S-ONEYES-11: a VM that an earlier run left off, and that cannot move now, is started where it is' {
        $good = @(Get-HVAcrossRecord)
        Set-HVAcrossCutOff
        Save-HVAcrossMoves -Moves (@($good) + @(New-HVAcrossStarted))
        $global:HVYesStarts = 0
        Mock Start-VM { $global:HVYesStarts++; $row = @($global:HVAcross.Rows)[0]; $row.state = 'Running'; $row.running = $true }
        $null = Invoke-HVAcrossRun -Answers 'n', 'y', 'yes'
        $text = Get-HVAcrossText
        Get-HVYesPlaces | Should -Be 'APP-VM-01 AZL-N1 Running, APP-VM-02 AZN-01 Off, APP-VM-03 AZN-01 Running' -Because $text
        $text | Should -Match 'APP-VM-01 \(now on AZL-N1\): not moved: .*it was started again there'
        $global:HVYesStarts | Should -Be 1
        Remove-Variable -Name 'HVYesStarts' -Scope Global -ErrorAction SilentlyContinue
    }

    # Given a run that one yes covers; When somebody presses S while its first VM moves; Then that VM ends its move, and no further one goes off; So that
    # a server is not taken down at nine in the morning because the times of the table were an estimate; As measured by the places and the lines.
    It 'S-ONEYES-9: S in the window ends the run after the VM that is moving' {
        $global:HVYesKeys = 0
        Mock Read-PendingKeys { $global:HVYesKeys++; if ($global:HVYesKeys -eq 2) { 'aSb' } else { '' } }
        $run = Invoke-HVAcrossRun -Answers 'y', 'yes'
        Get-HVYesPlaces | Should -Be 'APP-VM-01 AZN-01 Running, APP-VM-02 AZL-N2 Off, APP-VM-03 AZL-N2 Running'
        $text = Get-HVAcrossText
        foreach ($name in 'APP-VM-02', 'APP-VM-03') { $text | Should -Match "$name \(now on AZL-N2\): not started: S was pressed in this window" }
        $run.Exit | Should -Be 1
        Remove-Variable -Name 'HVYesKeys' -Scope Global -ErrorAction SilentlyContinue
    }

    # Given a run that one yes covers; When a VM is on its new node without its cluster role, or without its network, though none of its tasks failed; Then
    # the run keeps why no further VM is started; and a VM that did not move, or a run with every question, ends nothing; So that one missing right does
    # not hit a whole list at night; As measured by the reason that the run keeps.
    It 'S-ONEYES-12: a VM without its cluster role ends the run, also when none of its tasks failed' {
        foreach ($case in @(@($true, $true, $false, '', 'APP-VM-01 before it has no cluster role in AZL-NEW'),
                @($true, $true, $true, 'no address', 'APP-VM-01 before it came back without its network'),
                @($true, $true, $true, '', ''), @($true, $false, $false, '', ''), @($false, $true, $false, '', ''))) {
            $run = @{ OneYes = $case[0]; Stop = ''; Results = @(); Scan = @{ To = @{ Name = 'AZL-NEW' } } }
            Set-AcrossRunStop -Run $run -Ctx @{ Name = 'APP-VM-01'; Moved = $case[1]; CareOn = $case[2]; NetLost = $case[3] }
            $run.Stop | Should -BeExactly $case[4]
        }
    }

    # Given a first move whose VM came back without its network, beside a good one to another cluster, and an account in the group Protected Users; When
    # VMs are marked; Then the one yes is not offered, and the line says why; and Given AZN-01 lacks a switch name; Then the switch is asked before it; So
    # that a night begins only on proven ground, and nothing waits once the yes is given; As measured by the lines and the order of the questions.
    It 'S-ONEYES-10: it is offered on proven ground alone, and what has to be chosen is asked before it' {
        $bad = @(Get-HVAcrossRecord)[0]
        $bad.result = 'moved by copy (it was away for 10:30); WITHOUT its network: it had the address 10.10.50.21 before the move'
        $other = @(Get-HVAcrossRecord)[0]
        $other.toCluster = 'AZL-OTHER'
        Save-HVAcrossMoves -Moves @($bad, $other)
        $null = Invoke-HVAcrossRun -Answers 'y', 'n'
        Get-HVAcrossText | Should -Match 'One yes for all marked VMs is offered once .* came back with its network and its cluster role'
        Reset-HVYesWorld
        $global:HVAcross.Sids = @('S-1-5-21-111-222-333-513', 'S-1-5-21-111-222-333-525')
        Mock Get-MoveTokenSids { @($global:HVAcross.Sids) }
        $null = Invoke-HVAcrossRun -Answers 'y', 'y', 'n'
        Get-HVAcrossText | Should -Match 'One yes for all marked VMs is not offered to an account in the group Protected Users'
        Reset-HVYesWorld
        Mock Get-MoveTokenSids { @('S-1-5-21-111-222-333-513') }
        Mock Select-AcrossSwitches { Write-Line 'INFO' 'THE SWITCH IS CHOSEN'; @{} }
        Mock Read-TypedYes { Write-Line 'INFO' 'THE ONE YES'; $true }
        $null = Invoke-HVAcrossRun -Answers 'y'
        Get-HVAcrossText | Should -Match 'THE SWITCH IS CHOSEN .*THE ONE YES'
        Should -Invoke Select-AcrossSwitches -Times 1 -Exactly
    }

    # Given a VM whose move ended, on a network that comes and goes; When the read of what became of it fails twice, and then works; Then the VM has its
    # line as always; When it fails to the last; Then its line says so and names it as failed, the VMs after it are not started, and the table is
    # written; So that the person in the morning finds every VM in it; As measured by the lines, the waits and the exit code.
    It 'S-ACROSS-144: what cannot be read at the end of a move is read again, and every VM has its line in the table' {
        $global:HVYesReads = 2
        $was = ${function:Close-AcrossMoved}
        Mock Start-Sleep { }
        Mock Close-AcrossMoved { if ($global:HVYesReads-- -gt 0) { throw 'The RPC server is unavailable.' }; & $was -Run $Run -Ctx $Ctx -Word $Word }
        (Invoke-HVAcrossRun -Answers 'y', 'yes').Exit | Should -Be 0 -Because (Get-HVAcrossText)
        Get-HVAcrossText | Should -Match 'WARN What became of APP-VM-01 could not be read: The RPC server is unavailable\. It is read again every minute'
        Reset-HVYesWorld
        $global:HVYesReads = 100000
        (Invoke-HVAcrossRun -Answers 'y', 'yes').Exit | Should -Be 3
        $text = Get-HVAcrossText
        $text | Should -Match 'APP-VM-01 \(now on \?\): where it is, whether it runs and whether it has its cluster role could not be read'
        100000 - $global:HVYesReads | Should -Be 60 -Because 'it is read again every minute, for an hour'
        foreach ($name in 'APP-VM-02', 'APP-VM-03') { $text | Should -Match "$name \(now on AZL-N2\): not started: a VM before it in this run failed" }
        Remove-Variable -Name 'HVYesReads' -Scope Global -ErrorAction SilentlyContinue
    }

    # Given a VM that answers no ping and takes a connection on a port before its move; When it takes none on that port afterwards; Then it is without its
    # network, and the run ends; When it does; Then its network is proven; and Given a VM that does neither before; Then the table says that its network
    # is not proven; So that eighteen VMs are not called moved while a VLAN is missing at the new server; As measured by the lines.
    It 'S-ACROSS-145: the network of a VM that answers no ping is proven by a connection, or the table says that it is not proven' {
        foreach ($case in @(@('3389', '3389', 'APP-VM-01 takes a connection at 10\.10\.50\.21:3389 again'),
                @('3389', '', 'WITHOUT its network: it took a connection at 10\.10\.50\.21:3389 before the move, and takes none on that port now'),
                @('', '', 'its network is not proven: it answered no ping and took no connection before its move'))) {
            Reset-HVYesWorld
            $global:HVYesDoors = @($case[0], $case[1])
            Mock Wait-ForValue { @(& $Read) }
            Mock Test-TcpPort {
                $on = $global:HVYesDoors[[int](@($global:HVAcross.Rows)[0].computer -eq 'AZN-01')]
                ("$ComputerName" -notlike '10.10.50.*' -or "$Port" -eq "$on")
            }
            @($global:HVAcross.Rows)[0].cards[0].Ips = @('10.10.50.21')
            $global:HVAcross.NewIps = @('10.10.50.21')
            $null = Invoke-HVAcrossRun -Answers 'y', 'yes'
            Get-HVAcrossText | Should -Match $case[2] -Because (Get-HVAcrossText)
        }
        Remove-Variable -Name 'HVYesDoors' -Scope Global -ErrorAction SilentlyContinue
    }
}
