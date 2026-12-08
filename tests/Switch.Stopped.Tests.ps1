# The undo of the switch step runs on every way out of it, the operator's Ctrl+C included, and the waits say that they wait. A stopped
# pipeline runs no catch block, only finally: the real functions of Network/Switch.ps1 and Network/SwitchVlan.ps1 run in a second PowerShell
# instance (small stand-ins for what they call), the pipeline is stopped while the step waits, and the marks are read. An ordinary error:
# the message carries the undo text once. After a stop while the switch was being made, the step looks for a switch that appears late and
# gives advice if none is found. Fictional names only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    Reset-HV
    $script:Marks = Join-Path (Get-HVFolder) 'marks.txt'
    $script:SwitchStand = @'
function Get-NodeSwitchFacts { @{ Rows = @(@{ Current = 'Port1'; Vlan = 0 }); HostCard = $true; Ips = @('10.0.0.5'); Saved = @(); Gateway = '10.0.0.1' } }
function New-VMSwitch { Add-Mark 'switch made' }
function Complete-NodeSwitch { Add-Mark 'waiting'; Start-Sleep -Seconds 30; Add-Mark 'network back' }
function Undo-NodeSwitch { Add-Mark 'undo ran'; 'UNDO-TEXT.' }
function Get-SwitchTrunkHint { '' }
function Write-Line { param($Status, $Text) Add-Mark "$Status $Text" }
'@
    # New-VMSwitch itself is what runs when the stop comes; the sleeps of the product do not wait (a function of the same name),
    # the one wait of the stand calls the real cmdlet by its full name.
    $script:MakingStand = @'
function Start-Sleep { param($Seconds) Add-Mark "slept $Seconds" }
function Get-NodeSwitchFacts { @{ Rows = @(@{ Current = 'Port1'; Vlan = 0 }); HostCard = $true; Ips = @('10.0.0.5'); Saved = @(); Gateway = '10.0.0.1' } }
function New-VMSwitch { Add-Mark 'waiting'; Microsoft.PowerShell.Utility\Start-Sleep -Seconds 30 }
function Get-SwitchState { Add-Mark 'looked'; $global:State }
function Undo-NodeSwitch { Add-Mark 'undo ran'; 'UNDO-TEXT.' }
function Get-SwitchTrunkHint { '' }
function Write-Line { param($Status, $Text) Add-Mark "$Status $Text" }
'@
    $script:VlanStand = @'
function Get-PortGateway { '10.0.0.1' }
function Get-HostCardIndex { 7 }
function Test-Gateway { $true }
function Complete-SwitchVlan { Add-Mark 'vlan moved' }
function Wait-HostNetwork { Add-Mark 'waiting'; Start-Sleep -Seconds 30; '' }
function Set-VMNetworkAdapterVlan { Add-Mark 'card untagged' }
function Restore-PortVlan { @() }
function Write-Line { param($Status, $Text) Add-Mark "$Status $Text" }
'@
}
AfterAll { Clear-HVExtraReview; Restore-HVEnvironment }

Describe 'Ctrl+C while New-NodeSwitch waits for the network' {
    BeforeAll {
        $script:Marked = Invoke-HVStoppedRun -Source @('Network/Switch.ps1', 'Network/SwitchVlan.ps1') -Stand $script:SwitchStand -MarkFile $script:Marks `
            -Call "New-NodeSwitch -Cfg @{ SwitchName = 'ExtSwitch' } -Plan @()"
    }

    It 'the switch was made and the step was waiting when it was stopped, and the network never came back' {
        $script:Marked | Should -Contain 'switch made'
        $script:Marked | Should -Contain 'waiting'
        $script:Marked | Should -Not -Contain 'network back'
    }
    It 'the undo still runs' {
        $script:Marked | Should -Contain 'undo ran'
    }
    It 'a WARN says that the step was stopped and what was undone' {
        $script:Marked | Should -Contain "WARN The switch step was stopped before the host's network was proven. UNDO-TEXT."
    }
    It 'the line before the undo comes first, and no advice about a late switch is given after a stop in the proof stage' {
        $before = 'WARN The switch step was stopped: it is undone now. Wait for the next line (up to a minute); do not press Ctrl+C again.'
        [array]::IndexOf($script:Marked, $before) | Should -BeGreaterThan -1
        [array]::IndexOf($script:Marked, $before) | Should -BeLessThan ([array]::IndexOf($script:Marked, 'undo ran'))
        @($script:Marked | Where-Object { $_ -match 'still appears later' }).Count | Should -Be 0
        @($script:Marked | Where-Object { $_ -match '^looked' }).Count | Should -Be 0
    }
}

Describe 'Ctrl+C while the switch itself is being made' {
    It 'no switch appears within six looks: the result line ends with the advice to remove it from the iDRAC console' {
        $stand = "`$global:State = 'absent'`n" + $script:MakingStand
        $marked = Invoke-HVStoppedRun -Source @('Network/Switch.ps1', 'Network/SwitchVlan.ps1') -Stand $stand -MarkFile $script:Marks `
            -Call "New-NodeSwitch -Cfg @{ SwitchName = 'ExtSwitch' } -Plan @()"
        @($marked | Where-Object { $_ -eq 'looked' }).Count | Should -Be 6
        @($marked | Where-Object { $_ -eq 'slept 5' }).Count | Should -Be 6
        $advice = " If a switch named 'ExtSwitch' still appears later (Get-VMSwitch), remove it from the iDRAC console: " +
            "Remove-VMSwitch -Name 'ExtSwitch' -Force."
        $marked | Should -Contain "WARN The switch step was stopped before the host's network was proven. UNDO-TEXT.$advice"
        [array]::IndexOf($marked, 'undo ran') | Should -BeGreaterThan ([array]::IndexOf($marked, 'waiting'))
    }
    It 'a switch that is there at the first look: no more looks, no sleep, and no advice' {
        $stand = "`$global:State = 'ready'`n" + $script:MakingStand
        $marked = Invoke-HVStoppedRun -Source @('Network/Switch.ps1', 'Network/SwitchVlan.ps1') -Stand $stand -MarkFile $script:Marks `
            -Call "New-NodeSwitch -Cfg @{ SwitchName = 'ExtSwitch' } -Plan @()"
        @($marked | Where-Object { $_ -eq 'looked' }).Count | Should -Be 1
        @($marked | Where-Object { $_ -match '^slept' }).Count | Should -Be 0
        $marked | Should -Contain "WARN The switch step was stopped before the host's network was proven. UNDO-TEXT."
    }
}

Describe 'Ctrl+C while Complete-SetupVlanMove waits' {
    BeforeAll {
        $script:Marked = Invoke-HVStoppedRun -Source @('Network/Switch.ps1', 'Network/SwitchVlan.ps1') -Stand $script:VlanStand -MarkFile $script:Marks `
            -Call "Complete-SetupVlanMove -Cfg @{ SwitchName = 'ExtSwitch' } -FinishRows @(@{ Vlan = 50; Current = 'Port1' }) -FinishCard `$true"
    }

    It 'the VLAN was being moved and the step was waiting for the network' {
        $script:Marked | Should -Contain 'vlan moved'
        $script:Marked | Should -Contain 'waiting'
    }
    It 'the undo still runs: the card is untagged and the ports get their VLAN back' {
        $script:Marked | Should -Contain 'card untagged'
    }
    It 'a WARN says that the step was stopped and that the VLAN is back' {
        $script:Marked | Should -Contain 'WARN Finishing the VLAN move was stopped on the way. The VLAN is back in the drivers of the ports.'
    }
}

Describe 'An ordinary error carries the undo text once' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Mock Get-NodeSwitchFacts { @{ Rows = @(@{ Current = 'Port1'; Vlan = 50 }); HostCard = $true; Ips = @('10.0.0.5'); Saved = @(); Gateway = '10.0.0.1' } }
        Mock Undo-NodeSwitch { Add-HVCall 'Undo-NodeSwitch'; 'UNDO-TEXT.' }
        Mock New-VMSwitch { }
    }

    It 'the proof fails: one undo, the text once in the message, and no "stopped" WARN' {
        Mock Complete-NodeSwitch { throw 'the gateway 10.0.0.1 does not answer' }
        $message = ''
        try { $null = New-NodeSwitch -Cfg (New-HVCfg) -Plan @() } catch { $message = $_.Exception.Message }
        $message | Should -Match "^the host's network did not come back through the switch \(the gateway 10\.0\.0\.1 does not answer\)\. UNDO-TEXT\."
        ([regex]::Matches($message, 'UNDO-TEXT')).Count | Should -Be 1
        Get-HVCallCount 'Undo-NodeSwitch' | Should -Be 1
        (Get-HVLineMatch 'was stopped before').Count | Should -Be 0
    }
    It 'the switch cannot be made: the same, with the first stage named' {
        Mock New-VMSwitch { throw 'switch refused' }
        $message = ''
        try { $null = New-NodeSwitch -Cfg (New-HVCfg) -Plan @() } catch { $message = $_.Exception.Message }
        $message | Should -Match '^the switch could not be made \(switch refused\)\. UNDO-TEXT\.'
        ([regex]::Matches($message, 'UNDO-TEXT')).Count | Should -Be 1
        Get-HVCallCount 'Undo-NodeSwitch' | Should -Be 1
    }
    It 'a step that goes well runs no undo' {
        Mock Complete-NodeSwitch { @('a note') }
        New-NodeSwitch -Cfg (New-HVCfg) -Plan @() | Should -Be @('a note')
        Get-HVCallCount 'Undo-NodeSwitch' | Should -Be 0
    }
}

Describe 'The waits say that they wait' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
    }

    It 'Wait-HostNetwork that runs to the end prints a line every 15 seconds: 8 lines, 15 to 120 of 120 s' {
        Mock Get-HostCardAddresses { @() }
        Wait-HostNetwork -Cfg (New-HVCfg) -Ips @('10.0.0.5') -Gateway '' | Should -Match 'after 120 s'
        $lines = @(Get-HVLineMatch "^INFO Waiting for the host's network through the switch: \d+ of 120 s\.$")
        $lines.Count | Should -Be 8
        $lines[0] | Should -Be "INFO Waiting for the host's network through the switch: 15 of 120 s."
        $lines[7] | Should -Be "INFO Waiting for the host's network through the switch: 120 of 120 s."
        Get-HVCallCount 'Start-Sleep:5' | Should -Be 24
    }
    It 'a wait that ends in the first 15 seconds prints no line' {
        Mock Get-HostCardAddresses { @('10.0.0.5') }
        Wait-HostNetwork -Cfg (New-HVCfg) -Ips @('10.0.0.5') -Gateway '' | Should -BeExactly ''
        (Get-HVLineMatch '^INFO Waiting for the host').Count | Should -Be 0
    }
    It 'Complete-NodeSwitch says that the switch is made, and that the proof takes up to three minutes, BEFORE the proof starts' {
        Mock Complete-SwitchVlan { }
        Mock Restore-HostCardAddress { '' }
        Mock Test-TeamMembers { @() }
        Mock Wait-HostNetwork { [void]$global:HVLines.Add('MARK the proof'); '' }
        $facts = @{ Rows = @(@{ Current = 'Port1' }); Vlan = 0; Extra = @(); Ips = @('10.0.0.5'); HostCard = $true; Saved = @(); Gateway = '10.0.0.1' }
        $null = Complete-NodeSwitch -Cfg (New-HVCfg) -Facts $facts
        $said = '^INFO The switch is made\. The host.s network is proven through it now; that can take up to three minutes\. ' +
            'If it does not come back, or if you stop the wizard now, the switch is removed again by itself\.$'
        $at = @(0..($global:HVLines.Count - 1) | Where-Object { $global:HVLines[$_] -match $said })
        $at.Count | Should -Be 1
        $proof = [array]::IndexOf(@($global:HVLines), 'MARK the proof')
        $proof | Should -BeGreaterThan $at[0]
    }
    It 'Test-TeamMember says which port it tests, then waits for the gateway' {
        Mock Wait-Gateway { $true }
        $card = @{ ManagementOS = $true; VMNetworkAdapterName = 'ExtSwitch' }
        Test-TeamMember -Card $card -Port 'Port2' -Gateway '10.0.0.1' | Should -BeExactly ''
        (Get-HVLineMatch '^INFO Testing the gateway through Port2 alone \(up to 30 s\)\.$').Count | Should -Be 1
    }
    It 'Test-TeamMember: a gateway that does not answer through the port throws, after the line was printed' {
        Mock Wait-Gateway { $false }
        $card = @{ ManagementOS = $true; VMNetworkAdapterName = 'ExtSwitch' }
        { Test-TeamMember -Card $card -Port 'Port2' -Gateway '10.0.0.1' } | Should -Throw '*does not answer through Port2 alone*'
        (Get-HVLineMatch '^INFO Testing the gateway through Port2 alone').Count | Should -Be 1
    }
}

Describe 'Undo-NodeSwitchRun and Wait-LateSwitch, in this session' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        $script:Facts = @{ Rows = @(@{ Current = 'Port1'; Vlan = 0 }); Saved = @() }
        $script:Cfg = New-HVCfg
        Mock Undo-NodeSwitch { [void]$global:HVLines.Add('MARK undo'); 'UNDO-TEXT.' }
        $script:Before = 'WARN The switch step was stopped: it is undone now. Wait for the next line (up to a minute); do not press Ctrl+C again.'
    }

    It 'a stop while the switch was made: the line before the undo, the undo, the result line, in that order' {
        Mock Get-SwitchState { 'absent' }
        Undo-NodeSwitchRun -Cfg $script:Cfg -Facts $script:Facts -Run @{ Why = ''; Made = $false; Undo = '' }
        $lines = @($global:HVLines)
        $lines[0] | Should -Be $script:Before
        $lines[1] | Should -Be 'MARK undo'
        $lines[2] | Should -Match "^WARN The switch step was stopped before the host's network was proven\. UNDO-TEXT\. If a switch named 'ExtSwitch' still"
        $lines.Count | Should -Be 3
    }
    It 'Wait-LateSwitch looks six times, five seconds apart, and gives up' {
        Mock Get-SwitchState { Add-HVCall 'Get-SwitchState'; 'absent' }
        Wait-LateSwitch -Cfg $script:Cfg | Should -BeFalse
        Get-HVCallCount 'Get-SwitchState' | Should -Be 6
        Get-HVCallCount 'Start-Sleep:5' | Should -Be 6
    }
    It 'Wait-LateSwitch finds a switch that appears on a later look and stops looking' {
        $global:HVLooks = 0
        Mock Get-SwitchState { $global:HVLooks++; if ($global:HVLooks -ge 3) { 'ready' } else { 'absent' } }
        Wait-LateSwitch -Cfg $script:Cfg | Should -BeTrue
        $global:HVLooks | Should -Be 3
        Get-HVCallCount 'Start-Sleep:5' | Should -Be 2
        Remove-Variable HVLooks -Scope Global
    }
    It 'a late switch is found: the result line has no advice' {
        Mock Get-SwitchState { 'ready' }
        Undo-NodeSwitchRun -Cfg $script:Cfg -Facts $script:Facts -Run @{ Why = ''; Made = $false; Undo = '' }
        @($global:HVLines)[2] | Should -Be "WARN The switch step was stopped before the host's network was proven. UNDO-TEXT."
    }
    It 'a stop after the switch was made (the proof stage): the same two lines, no look for a switch, no advice' {
        Mock Get-SwitchState { Add-HVCall 'Get-SwitchState'; 'absent' }
        Undo-NodeSwitchRun -Cfg $script:Cfg -Facts $script:Facts -Run @{ Why = ''; Made = $true; Undo = '' }
        Get-HVCallCount 'Get-SwitchState' | Should -Be 0
        @($global:HVLines) | Should -Be @($script:Before, 'MARK undo', "WARN The switch step was stopped before the host's network was proven. UNDO-TEXT.")
    }
    It 'an ordinary error prints nothing of this: the undo runs and the error carries the text' {
        Mock Get-SwitchState { Add-HVCall 'Get-SwitchState'; 'absent' }
        $run = @{ Why = 'switch refused'; Made = $false; Undo = '' }
        Undo-NodeSwitchRun -Cfg $script:Cfg -Facts $script:Facts -Run $run
        @($global:HVLines) | Should -Be @('MARK undo')
        $run.Undo | Should -Be 'UNDO-TEXT.'
        Get-HVCallCount 'Get-SwitchState' | Should -Be 0
    }
}
