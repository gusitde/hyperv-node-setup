# The world of a run of step 16 that one yes covers (Across/OneYes.ps1): that of Extra.Across.ps1 with a third VM, all three marked, and an earlier move
# on the same way in the record. Fictional names only. ASCII only.

# Three VMs are marked: 01 runs, 02 is off, 03 runs. Without -First this step has moved a VM on the same way before.
function global:Reset-HVYesWorld {
    param([switch]$First)
    Reset-HV; Install-HVMocks; Set-HVAcross; Install-HVAcrossMocks
    Mock Get-MoveDiskFiles { @(@($global:HVAcross.Rows | Where-Object { "$($_.id)" -eq "$($Vm.VMId)" })[0].files) }
    $third = New-HVAcrossRow -Name 'APP-VM-03' -Id '33333333-3333-4333-8333-333333333333' -On 'AZL-N2' -UsedGB 40
    $global:HVAcross.Rows = @($global:HVAcross.Rows) + @($third)
    $global:HVAcross.Roles['AZL-OLD'][$third.id] = 'APP-VM-03'
    $global:HVAcross.Mark = @('APP-VM-01', 'APP-VM-02', 'APP-VM-03')
    $global:HVPrompts.Clear()
    if ($First) { return }
    Save-HVAcrossMoves -Moves @([ordered]@{ id = [guid]::NewGuid().ToString(); name = 'SRV-OLD'; fromCluster = 'AZL-OLD'; fromNode = 'AZL-N1'
            fromFolder = 'x'; toCluster = 'AZL-NEW'; toNode = 'AZN-01'; toFolder = 'y'; startedAt = '2026-12-20T10:00:00Z'
            endedAt = '2026-12-20T11:00:00Z'; result = 'moved by copy (it was away for 10:30)'; state = 'Running'; role = ''; seconds = 630; bytes = [int64]30GB
            copySeconds = 600; disks = @(); kept = @(); group = $null })
}
# Where each VM is now, and its state, in one line; and the lines of the end table.
function global:Get-HVYesPlaces { return (@($global:HVAcross.Rows | ForEach-Object { "$($_.name) $($_.computer) $($_.state)" }) -join ', ') }
function global:Get-HVYesDeletes { return @(@($global:HVAcross.Calls) -like 'delete *').Count }
