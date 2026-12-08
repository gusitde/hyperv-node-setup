# Extra helpers of the tests of the step engine, the first page and the launcher. ASCII only.

# A step built in a test with New-FlowStep: its action and its check record their calls
# (Action:<id>, Check:<id>) in the call log.
#   Throw    the action throws this text      SetExit   the action sets Ctx.Exit      CheckOk  what the check answers
function global:New-HVStep {
    param([string]$Id = 'T.1', [string]$Name = 'Test step', [bool]$Needed = $true, [string]$Changes = 'server',
        [switch]$Typed, [string]$OnNo = 'stop', [bool]$CheckOk = $true, [string]$Throw = '', [int]$SetExit = 0)
    $action = {
        param($Ctx, $Step)
        Add-HVCall "Action:$($Step.Id)"
        if ($Throw) { throw $Throw }
        if ($SetExit) { $Ctx.Exit = $SetExit }
    }.GetNewClosure()
    $check = {
        param($Ctx, $Step)
        Add-HVCall "Check:$($Step.Id)"
        return @{ Ok = $CheckOk; Text = $(if ($CheckOk) { "good $($Step.Id)" } else { "bad $($Step.Id)" }) }
    }.GetNewClosure()
    return (New-FlowStep -Id $Id -Name $Name -Needed $Needed -Changes $Changes -Typed:$Typed -OnNo $OnNo `
        -Ask "Do $Id now?" -Action $action -Check $check)
}

# The calls of the steps in the log, in order: Action:1.1, Check:1.1 ...
function global:Get-HVStepCalls { return @($global:HVCalls | Where-Object { $_ -like 'Action:*' -or $_ -like 'Check:*' }) }

# The calls of a run without the reads of the preflight (Get-CimInstance) and without the questions (Read-Answer).
function global:Get-HVNonServerCalls { return @($global:HVCalls | Where-Object { $_ -ne 'Get-CimInstance' -and $_ -ne 'Read-Answer' }) }

# The exit codes that the faked phases of Install-HVMocksExtraFlow give, by function name (default 0).
function global:Set-HVFakeCode { param([string]$Name, [int]$Code) $global:HVFakeCodes[$Name] = $Code }

# Mocks for the tests of the first page: the phases, the readiness list, the preparation and the settings page
# only record that they were called and give the exit code set with Set-HVFakeCode. Call after Install-HVMocks.
function global:Install-HVMocksExtraFlow {
    $global:HVFakeCodes = @{}
    Mock Invoke-PhaseSetup { Add-HVCall 'Invoke-PhaseSetup'; [int]$global:HVFakeCodes['Invoke-PhaseSetup'] }
    Mock Invoke-PhaseLink { Add-HVCall 'Invoke-PhaseLink'; [int]$global:HVFakeCodes['Invoke-PhaseLink'] }
    Mock Invoke-PhaseScan { Add-HVCall 'Invoke-PhaseScan'; [int]$global:HVFakeCodes['Invoke-PhaseScan'] }
    Mock Invoke-PhaseReport { Add-HVCall 'Invoke-PhaseReport'; [int]$global:HVFakeCodes['Invoke-PhaseReport'] }
    Mock Invoke-CheckReady { Add-HVCall 'Invoke-CheckReady'; [int]$global:HVFakeCodes['Invoke-CheckReady'] }
    Mock Invoke-PrepareMove { Add-HVCall 'Invoke-PrepareMove'; [int]$global:HVFakeCodes['Invoke-PrepareMove'] }
    Mock Show-Settings { Add-HVCall 'Show-Settings'; [int]$global:HVFakeCodes['Show-Settings'] }
}

# The remove-all for AfterAll of the files that use the helpers above.
function global:Remove-HVExtraFlow { Remove-Variable -Name HVFakeCodes -Scope Global -ErrorAction SilentlyContinue }

# The changing commands that belong to a phase's own tasks (Phase 1: the server changes of phase 1, which are every changing
# command except the three below; 2: the delegation and the ticket refresh; 3: the transfer test; 4: none).
$global:HVOtherPhaseCmdlets = @('Add-DirectoryDelegation', 'Invoke-TicketPurge', 'Measure-TransferPath')
$global:HVPhaseOwn = @{ 2 = @('Add-DirectoryDelegation', 'Invoke-TicketPurge'); 3 = @('Measure-TransferPath'); 4 = @() }

# The changing calls of the last run that are NOT the phase's own tasks.
function global:Get-HVForeignChanges {
    param([int]$Phase)
    $changes = @(Get-HVChangeCalls)
    if ($Phase -eq 1) { return @($changes | Where-Object { $global:HVOtherPhaseCmdlets -contains $_ }) }
    return @($changes | Where-Object { $global:HVPhaseOwn[$Phase] -notcontains $_ })
}

# A host for a phase that starts alone. blank: Hyper-V not installed, a RAW disk. ended: phase 1 is done, a cluster of three
# nodes with VMs is there. Call Install-HVMocks after it.
function global:Initialize-HVAloneHost {
    param([ValidateSet('blank', 'ended')][string]$Kind)
    Reset-HV -Kind $Kind
    if ($Kind -eq 'blank') { return }
    $W = $global:HVWorld
    Set-HVScanFacts $W
    Add-HVCluster -W $W
    $W.Nodes['azl-n1.corp.example'].VMs = @((New-HVClusterVm -Name 'APP-SQL01' -Cpu 16 -MemGB 128 -DiskGB 1200 -UsedGB 820 -Vlan 210),
        (New-HVClusterVm -Name 'DC01' -Cpu 2 -MemGB 8 -DiskGB 127 -UsedGB 38))
    $W.Nodes['azl-n2.corp.example'].VMs = @((New-HVClusterVm -Name 'FS01' -Cpu 4 -MemGB 16 -DiskGB 2400 -UsedGB 1730))
}
