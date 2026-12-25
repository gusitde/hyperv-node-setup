# A planned VM that a move by copy leaves at the destination (Move/CopyUndo.ps1, Move/CopyRun.ps1, Move/Facts.ps1,
# Phases/MoveBroken.ps1, Phases/MoveBrokenFix.ps1). Hyper-V makes a planned VM of the copied configuration when it reads it
# (Compare-VM -Register) and keeps it until Import-VM: Get-VM -Id finds it, the list of all VMs does not. Its WMI class is
# Msvm_PlannedComputerSystem (Name = the VM's id); it is discarded by DestroySystem of Msvm_VirtualSystemManagementService. The
# CIM reads and the method are stand-ins here. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Id = 'a1b2c3d4-e5f6-4a7b-8c9d-0e1f2a3b4c5d'
    $script:Node = 'azl-n1.corp.example'
    $script:Folder = 'C:\ClusterStorage\Volume1\APP-COPY03'
    $script:Cfg = @{ SettleSeconds = 0; PollSeconds = 1 }
    function script:New-HVPlanned { param([string]$Class = 'Msvm_PlannedComputerSystem')
        [pscustomobject]@{ Name = $script:Id.ToUpper(); CimSystemProperties = [pscustomobject]@{ ClassName = $Class } } }
    # The VM at its source is off and has no disk, as its copy found it; at the destination there is none.
    function script:Set-UndoSource {
        Mock Get-MoveDiskFiles { }
        Mock Get-MoveCopyVM { if ($Side -eq 'from') { [pscustomobject]@{ Name = 'APP-COPY03'; State = 'Off'; ConfigurationLocation = 'C:\VMs\APP-COPY03' } } }
    }
    function script:New-UndoPlan {
        $row = [pscustomobject]@{ name = 'APP-COPY03'; id = $script:Id; startAction = 'StartIfRunning'; files = @(); cards = @() }
        New-MovePlan -Row $row -Vm ([pscustomobject]@{ State = 'Running' }) -From '' -FromLabel '' -To $script:Node -ToLabel 'AZL-N1' -Folder $script:Folder
    }
    # The stand-ins of Hyper-V's WMI service: the planned VMs of each computer, the service, and DestroySystem with its answer.
    function script:Install-HVPlannedMocks {
        $global:HVPlannedOn = @{ $script:Node = @(New-HVPlanned) }
        $global:HVDestroyCode = 0
        $global:HVOrder = @()
        Mock Get-CimInstance { @($global:HVPlannedOn["$ComputerName"] | Where-Object { $_ }) } -ParameterFilter { $ClassName -eq 'Msvm_PlannedComputerSystem' }
        Mock Get-CimInstance { [pscustomobject]@{ Of = 'service'; On = "$ComputerName" } } -ParameterFilter {
            $ClassName -eq 'Msvm_VirtualSystemManagementService' }
        Mock Invoke-CimMethod -RemoveParameterType 'InputObject' {
            $global:HVOrder += 'discard'
            if ($global:HVDestroyCode -eq 0) { $global:HVPlannedOn["$($InputObject.On)"] = @() }
            [pscustomobject]@{ ReturnValue = $global:HVDestroyCode }
        }
    }
    $script:ReadFilter = { $ClassName -eq 'Msvm_PlannedComputerSystem' -and $Namespace -eq 'root\virtualization\v2' -and
        $ComputerName -eq $script:Node -and $Filter -eq "Name='$($script:Id)'" }
    $script:DestroyFilter = { $MethodName -eq 'DestroySystem' -and $InputObject.Of -eq 'service' -and
        $Arguments.AffectedSystem.CimSystemProperties.ClassName -eq 'Msvm_PlannedComputerSystem' -and $Arguments.AffectedSystem.Name -eq $script:Id.ToUpper() }
    $script:Hand = "discard it by hand there: `$s = Get-CimInstance -ComputerName '$($script:Node)' -Namespace root\virtualization\v2 -ClassName " +
        "Msvm_VirtualSystemManagementService; `$p = Get-CimInstance -ComputerName '$($script:Node)' -Namespace root\virtualization\v2 -ClassName " +
        "Msvm_PlannedComputerSystem -Filter `"Name='$($script:Id)'`"; Invoke-CimMethod -InputObject `$s -MethodName DestroySystem -Arguments " +
        '@{ AffectedSystem = $p }'
}
AfterAll { Restore-HVEnvironment }

Describe 'A planned VM that a move by copy leaves at the destination' {
    BeforeEach {
        Initialize-HVMoveTest
        Clear-HVRun
        Install-HVPlannedMocks
    }

    # S-COPYUNDO-1 A copy that Hyper-V read and did not import leaves no planned VM behind.
    #   Given   a VM that ran, moved by copy to AZL-N1; Hyper-V reads the copy there (Compare-VM -Register makes its planned VM) and
    #           then does not take it; then a planned VM that Hyper-V refuses to discard; then an object of the class
    #           Msvm_ComputerSystem,
    #   When    the move undoes itself (Undo-MoveCopy), and when that object is given to the discard,
    #   Then    the VM is started again first of all, the planned VM of its id on AZL-N1 is discarded by DestroySystem before the copies
    #           are removed, and read back gone; Import-VM never runs; the error says that it was discarded; when Hyper-V refuses,
    #           the error says what was put back, that the planned VM is still there and the command that discards it by hand; a
    #           Msvm_ComputerSystem is never given to DestroySystem,
    #   So that a failed copy leaves the destination as it was, and the next move of the VM does not meet a planned VM of its id,
    #   As measured by the calls of Get-CimInstance and Invoke-CimMethod, their order against the removal and the start, and the error.
    It 'S-COPYUNDO-1: a failed copy discards the planned VM at the destination and reads back that it is gone' {
        $global:HVPlannedOn[$script:Node] = @()
        Set-UndoSource
        Mock Stop-MoveCopyVM { @{ Ran = $true; Vm = [pscustomobject]@{ Name = 'APP-COPY03' }; Beat = '' } }
        Mock Copy-MoveFiles { }
        Mock Compare-VM { if ($Register) { $global:HVPlannedOn[$script:Node] = @(New-HVPlanned); return @{ VM = 'planned' } }
            @{ Incompatibilities = @(@{ MessageId = 13000; Message = 'The copy is not taken.' }) } }
        foreach ($name in 'Set-MoveCopyDisks', 'Connect-MoveCopyCards', 'Import-VM') { Mock $name { } }
        Mock Remove-MoveCopies { $global:HVOrder += 'copies'; @() }
        Mock Start-VM { $global:HVOrder += 'start' }
        $list = @(@{ Kind = 'configuration'; Leaf = 'A1B2.vmcx' })
        $tail = ' Nothing was moved: the copies were removed, and APP-COPY03 was started again where it was. The planned VM that Hyper-V had made ' +
            'of the copy on AZL-N1 was discarded (checked: it is gone).'
        { $null = Invoke-MoveCopySteps -Plan (New-UndoPlan) -Cfg $script:Cfg -List $list -Run @{ Stage = '' } } |
            Should -Throw "Hyper-V on AZL-N1 does not take the copy: *.$tail"
        $global:HVOrder | Should -Be @('start', 'discard', 'copies')
        Should -Invoke Invoke-CimMethod -Times 1 -Exactly -ParameterFilter $script:DestroyFilter
        Should -Invoke Get-CimInstance -Times 2 -Exactly -ParameterFilter $script:ReadFilter -Because 'it is read, then read back'
        Should -Invoke Import-VM -Times 0 -Exactly

        $global:HVDestroyCode = 32775
        $global:HVPlannedOn[$script:Node] = @(New-HVPlanned)
        $said = Undo-MoveCopy -Plan (New-UndoPlan) -Cfg $script:Cfg -Stop @{ Ran = $false } -List $list
        $said | Should -BeExactly ('Nothing was moved: the copies were removed. The planned VM that Hyper-V made of the copy on AZL-N1 is still there ' +
            '(Hyper-V answered the order to discard it with the code 32775): a VM of its id that Get-VM -Id finds there and the list of VMs ' +
            "(Get-VM) does not show is one; $($script:Hand). After a discard by hand, start the wizard again: the Hyper-V module of a wizard " +
            'that runs does not see a discard made in another window.')

        Remove-MovePlannedVM -Planned (New-HVPlanned -Class 'Msvm_ComputerSystem') -Fqdn $script:Node -Cfg $script:Cfg |
            Should -BeExactly "it is read as 'Msvm_ComputerSystem', not as a planned VM, so it was not touched"
        Should -Invoke Invoke-CimMethod -Times 2 -Exactly -Because 'the refused discard was asked once, the VM never'
    }

    # S-COPYUNDO-2 A planned VM is never taken for a VM, and it is named where the wizard says where a VM is.
    #   Given   Get-VM -Id on AZL-N2 finds a VM of the id that the list of all VMs of AZL-N2 does not hold (a planned VM), and no
    #           VM of the id is anywhere else; then a real VM of the id on AZL-N1 as well,
    #   When    step 5 reads the VM on AZL-N2 and where the id is registered,
    #   Then    the VM on AZL-N2 is $null and marked planned; the id is on no node, with AZL-N2 named as the place of a planned VM;
    #           the sentence says "found neither on this server nor on a usable node; a planned VM of its id ... is on AZL-N2"; with
    #           the real VM, AZL-N1 holds it and AZL-N2 is still named only as a planned VM,
    #   So that a copy that was read and never imported is never moved, started, removed or counted as the VM,
    #   As measured by Get-MoveVM, Read-MoveVM, Find-MoveVM and the sentence.
    It 'S-COPYUNDO-2: a VM that Get-VM -Id finds and the list of VMs does not hold is a planned VM, named as such' {
        $global:HVRealOn = @()
        Mock Get-VM {
            $hit = [pscustomobject]@{ VMId = [guid]$script:Id; Name = 'APP-COPY03'; State = 'Off' }
            if ($PesterBoundParameters.ContainsKey('Id')) { if ("$ComputerName" -like 'azl-n*') { $hit }; return }
            if ($global:HVRealOn -contains "$ComputerName") { $hit }
        }
        $nodes = @(@{ Name = 'AZL-N1'; Fqdn = 'azl-n1.corp.example' }, @{ Name = 'AZL-N2'; Fqdn = 'azl-n2.corp.example' })
        $global:HVRealOn = @('azl-n1.corp.example')
        Get-MoveVM -Id $script:Id -Fqdn 'azl-n2.corp.example' | Should -BeNullOrEmpty
        (Read-MoveVM -Id $script:Id -Fqdn 'azl-n2.corp.example').Planned | Should -BeTrue
        (Read-MoveVM -Id $script:Id -Fqdn 'azl-n1.corp.example').Planned | Should -BeFalse
        (Get-MoveVM -Id $script:Id -Fqdn 'azl-n1.corp.example').Name | Should -Be 'APP-COPY03'
        $where = Find-MoveVM -Id $script:Id -Nodes $nodes
        "$($where.Here)|$(@($where.Nodes) -join ',')|$(@($where.Planned) -join ',')" | Should -Be 'False|AZL-N1|AZL-N2'

        $global:HVRealOn = @()
        $where = Find-MoveVM -Id $script:Id -Nodes $nodes
        "$($where.Here)|$(@($where.Nodes) -join ',')|$(@($where.Planned) -join ',')" | Should -Be 'False||AZL-N1,AZL-N2'
        Get-MoveWhereText -Where @{ Here = $false; Nodes = @(); Unread = @(); Planned = @('AZL-N2') } | Should -BeExactly (
            'found neither on this server nor on a usable node; a planned VM of its id (a copy read by Hyper-V and never imported: not a VM) is on AZL-N2')
    }

    # S-COPYUNDO-3 The repair of a broken copy names a planned VM of its id at the destination and discards it before the files.
    #   Given   an open mark of a copy of APP-COPY03 to AZL-N1 that ran, the VM off on this server, no VM of its id on AZL-N1 but a
    #           planned VM of its id there; then a planned VM that Hyper-V refuses to discard; then a VM of AZL-N1 whose
    #           configuration is in the folder of the copy,
    #   When    the page of step 5 reads the mark and the person types yes to the removal,
    #   Then    the line names the planned VM; the question asks to discard it and remove the files, with the command; it is discarded
    #           by DestroySystem, read back gone and said in an OK line, and only then are the files removed; a refused discard
    #           leaves the files and says how to discard it by hand; the folder in use is still not offered, and nothing is asked,
    #   So that the repair leaves the node as it was before the copy, and never at the cost of a VM that uses the folder,
    #   As measured by the line, the question, the order of the discard and the removal, the lines after it, and the prompts.
    It 'S-COPYUNDO-3: the repair of a broken copy names the planned VM, discards it before the files, and still refuses a folder in use' {
        $mark = [ordered]@{ at = '2026-12-10 12:00'; vm = 'APP-COPY03'; id = $script:Id; way = 'to the cluster'; node = $script:Node
            nodeLabel = 'AZL-N1'; folder = $script:Folder; files = @(); state = 'Running'; startAction = 'StartIfRunning'; ended = ''; result = '' }
        Mock Get-MoveVM { if ($Fqdn) { $null } else { [pscustomobject]@{ Name = 'APP-COPY03'; State = 'Off' } } }
        $now = Read-MoveBrokenNow -Mark $mark
        Get-MoveBrokenLine -Now $now | Should -BeLike ('*Read now: it is registered on this server, Off (it was Running before the move); no VM of ' +
            'its id is on AZL-N1, but a planned VM of its id is (the copy, read by Hyper-V and never imported); no file of the copy is left in*')
        Mock Get-VM { @() }
        Mock Get-ClusterResource { @() }
        Mock Remove-MoveBrokenFiles { $global:HVOrder += 'files' }
        $run = @{ Cfg = $script:Cfg; Cluster = 'AZL-CLUSTER'; ClusterAddress = $script:Node; Others = @()
            Nodes = @(@{ Name = 'AZL-N1'; Fqdn = $script:Node }) }
        Set-HVAnswers @('yes')
        Request-MoveBrokenRemove -Run $run -Now $now | Should -BeTrue
        @(Get-HVConsoleMatch 'Discard the planned VM and remove the files of the broken copy of APP-COPY03 on AZL-N1\?').Count | Should -Be 1
        @(Get-HVConsoleMatch '^  What:    Discards the planned VM of its id that Hyper-V holds on AZL-N1').Count | Should -Be 1
        @(Get-HVConsoleMatch "^  Command: Remove-VM -VM \(Get-VM -ComputerName '[^']+' -Id '[^']+'\) -Force ").Count | Should -Be 1
        $global:HVOrder | Should -Be @('discard', 'files')
        Should -Invoke Invoke-CimMethod -Times 1 -Exactly -ParameterFilter $script:DestroyFilter
        $wmi = ' If the move then fails with a delete, start the wizard again\.'
        @(Get-HVLineMatch "^OK checked: no planned VM of APP-COPY03 is left on AZL-N1\.$wmi`$").Count | Should -Be 1 -Because 'it was discarded through WMI'

        $global:HVOrder = @(); $global:HVDestroyCode = 32775; $global:HVPlannedOn[$script:Node] = @(New-HVPlanned)
        Set-HVAnswers @('yes')
        Request-MoveBrokenRemove -Run $run -Now $now | Should -BeFalse
        $global:HVOrder | Should -Be @('discard')
        $refused = 'WARN The planned VM of APP-COPY03 on AZL-N1 could not be discarded (Hyper-V answered the order to discard it with the code ' +
            "32775): the files of the copy stay. Discard it there by hand: `$s = Get-CimInstance -ComputerName '$($script:Node)'"
        @(Get-HVLineMatch ('^' + [regex]::Escape($refused))).Count | Should -Be 1

        Clear-HVRun
        Mock Get-VM { @([pscustomobject]@{ Name = 'APP-OTHER02'; ConfigurationLocation = $script:Folder; Path = '' }) }
        Mock Get-MoveDiskFiles { @() }
        Request-MoveBrokenRemove -Run $run -Now $now | Should -BeFalse
        @(Get-HVLineMatch '^WARN The files of the broken copy of APP-COPY03 are not offered for removal: the VM APP-OTHER02 has its').Count | Should -Be 1
        $global:HVPrompts.Count | Should -Be 0
        Should -Invoke Invoke-CimMethod -Times 2 -Exactly
    }

    # S-COPYUNDO-4 Before the shut-down, a planned VM of the id on the picked node is said, and discarded only after a yes.
    #   Given   a VM on this server that moves by copy to AZL-N1, the node the person picked, and a planned VM of its id on AZL-N1,
    #   When    the move checks what it can before the shut-down, and the person answers n, then Enter, then y; then once more,
    #   Then    the planned VM is looked for on AZL-N1 by the VM's id; on n and on Enter (the default is no) nothing is discarded, the
    #           VM is not shut down and the error says that nothing was moved and how to discard it by hand; on y it is discarded,
    #           read back gone and said in an OK line, and the files to copy are returned; once it is gone nothing is asked,
    #   So that no VM is shut down for a copy that would meet a planned VM of its own id, and nothing is discarded unasked,
    #   As measured by the reads of Msvm_PlannedComputerSystem, DestroySystem, the shut-down, the questions and the lines.
    It 'S-COPYUNDO-4: before the shut-down a planned VM of its id on the picked node is said, and discarded only after a yes' {
        $plan = New-UndoPlan
        Mock Get-MoveCopyVM { [pscustomobject]@{ Name = 'APP-COPY03'; ConfigurationLocation = 'C:\VMs\APP-COPY03' } }
        Mock Get-MoveCopyList { @(@{ Kind = 'configuration'; Leaf = 'A1B2.vmcx' }) }
        Mock Assert-MoveFolderNow { }
        Mock Stop-MoveCopyVM { }
        $no = ('APP-COPY03 is not moved: the planned VM of its id on AZL-N1 stays. Nothing was moved. Discard it there by hand: *. After a ' +
            'discard by hand, start the wizard again: *')
        Set-HVAnswers @('n', '')
        { $null = Invoke-VMCopyMove -Plan $plan -Cfg $script:Cfg } | Should -Throw $no
        { $null = Invoke-VMCopyMove -Plan $plan -Cfg $script:Cfg } | Should -Throw $no
        Should -Invoke Stop-MoveCopyVM -Times 0 -Exactly
        Should -Invoke Invoke-CimMethod -Times 0 -Exactly
        Should -Invoke Get-CimInstance -Times 2 -Exactly -ParameterFilter $script:ReadFilter
        @(Get-HVConsoleMatch 'Discard the planned VM of APP-COPY03 on AZL-N1\?').Count | Should -Be 2

        Set-HVAnswers @('y')
        @(Get-MoveCopyReady -Plan $plan -Cfg $script:Cfg).Count | Should -Be 1
        Should -Invoke Invoke-CimMethod -Times 1 -Exactly -ParameterFilter $script:DestroyFilter
        $ok = '^OK checked: the planned VM of APP-COPY03 on AZL-N1 is discarded\. If the move then fails with a delete, start the wizard again\.$'
        @(Get-HVLineMatch $ok).Count | Should -Be 1 -Because 'Get-VM -Id does not find it here, so it was discarded through WMI'
        Clear-HVRun
        @(Get-MoveCopyReady -Plan $plan -Cfg $script:Cfg).Count | Should -Be 1
        $global:HVPrompts.Count | Should -Be 0 -Because 'no planned VM is left, so nothing is asked'
    }

    # S-COPYSTALE-1 A discard keeps Hyper-V's module of this window in task, and a register that names a delete says to start again.
    #   Given   a planned VM of the id of APP-COPY03 on AZL-N1 that Get-VM -Id finds there and the list of VMs does not hold; then one
    #           that Remove-VM refuses, found before the shut-down and discarded after a yes; then one with a VM of its id registered
    #           there as well; then a copy whose Compare-VM -Register fails with "Deleting 'APP-COPY03' failed.",
    #   When    the planned VM is discarded (Remove-MovePlannedVM, Confirm-MoveCopyPlanned), and the move by copy registers its copy
    #           (Invoke-MoveCopySteps),
    #   Then    it is discarded by Remove-VM -Force on the object that Get-VM -Id returned and not by DestroySystem, said in the detail
    #           log; a refused Remove-VM falls back to DestroySystem, and its OK line says "If the move then fails with a delete, start
    #           the wizard again."; with a registered VM of the id Remove-VM is not called at all, each said in the detail log; the
    #           error of the failed register says "start the wizard again (a new PowerShell window) and run the move once more",
    #   So that the next Compare-VM -Register of the id in this window does not try to delete a planned VM that is gone, and when it
    #           still does, the person reads the one task that clears it,
    #   As measured by the calls of Remove-VM and DestroySystem in their order, the FACT entries, the OK line, and the error.
    It 'S-COPYSTALE-1: a planned VM is discarded through the Hyper-V module, a WMI discard says start again on a delete, and so does the register' {
        $global:HVHeld = [pscustomobject]@{ VMId = [guid]$script:Id; Name = 'APP-COPY03'; State = 'Off' }
        $global:HVRealOn = $false; $global:HVRefuse = $false; $global:HVFacts = @()
        Mock Get-VM { if ($PesterBoundParameters.ContainsKey('Id') -or $global:HVRealOn) { $global:HVHeld } }
        Mock Remove-VM { $global:HVOrder += 'remove-vm'; if ($global:HVRefuse) { throw 'The operation failed.' }; $global:HVPlannedOn[$script:Node] = @() }
        Mock Write-DetailLog { $global:HVFacts += "$Kind $Text" }
        Remove-MovePlannedVM -Planned (New-HVPlanned) -Fqdn $script:Node -Cfg $script:Cfg | Should -BeExactly ''
        @($global:HVOrder) | Should -Be @('remove-vm')
        Should -Invoke Remove-VM -Times 1 -Exactly -ParameterFilter { $VM.Name -eq 'APP-COPY03' -and $Force }
        Should -Invoke Invoke-CimMethod -Times 0 -Exactly
        @($global:HVFacts -like "FACT planned VM $($script:Id.ToUpper()) on ${script:Node}: discarded through the Hyper-V module (Remove-VM -Force)").Count |
            Should -Be 1

        $global:HVRefuse = $true; $global:HVOrder = @(); $global:HVPlannedOn[$script:Node] = @(New-HVPlanned)
        Set-UndoSource
        Mock Get-MoveCopyList { @(@{ Kind = 'configuration'; Leaf = 'A1B2.vmcx' }) }
        Mock Assert-MoveFolderNow { }
        Set-HVAnswers @('y')
        @(Get-MoveCopyReady -Plan (New-UndoPlan) -Cfg $script:Cfg).Count | Should -Be 1
        @($global:HVOrder) | Should -Be @('remove-vm', 'discard')
        @(Get-HVLineMatch ('^OK checked: the planned VM of APP-COPY03 on AZL-N1 is discarded\. If the move then fails with a delete, start the ' +
            'wizard again\.$')).Count | Should -Be 1
        @($global:HVFacts -like '*discarded through WMI (DestroySystem), not the Hyper-V module: Remove-VM refused it (The operation failed)').Count |
            Should -Be 1
        $global:HVRefuse = $false; $global:HVRealOn = $true; $global:HVOrder = @(); $global:HVPlannedOn[$script:Node] = @(New-HVPlanned)
        Remove-MovePlannedVM -Planned (New-HVPlanned) -Fqdn $script:Node -Cfg $script:Cfg | Should -BeExactly ''
        @($global:HVOrder) | Should -Be @('discard')
        @($global:HVFacts -like '*not the Hyper-V module: a VM of that id is registered there, so Remove-VM is not used').Count | Should -Be 1
        Should -Invoke Invoke-CimMethod -Times 2 -Exactly -ParameterFilter $script:DestroyFilter

        Mock Stop-MoveCopyVM { @{ Ran = $false } }
        Mock Copy-MoveFiles { }
        Mock Remove-MoveCopies { @() }
        Mock Compare-VM { throw "Deleting 'APP-COPY03' failed." }
        $list = @(@{ Kind = 'configuration'; Leaf = 'A1B2.vmcx' })
        { $null = Invoke-MoveCopySteps -Plan (New-UndoPlan) -Cfg $script:Cfg -List $list -Run @{ Stage = '' } } | Should -Throw (
            'Hyper-V on AZL-N1 could not register the copy: start the wizard again (a new PowerShell window) and run the move once more. The ' +
            "Hyper-V module of this window may still hold an old planned VM of APP-COPY03 that is gone (Hyper-V said: Deleting 'APP-COPY03' " +
            'failed). Nothing was moved: the copies were removed.')
    }
}
