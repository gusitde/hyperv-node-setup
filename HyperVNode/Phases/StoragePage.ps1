# The storage page, helper D of the first page: it comes before step 1. Step 1 needs a place for the
# VMs that is there already (a volume, free space, an empty disk). Where a server has none, or the
# one it has is not to be used, the place is made here first. Each way is a page of its own that
# explains itself and asks before it changes anything.

# The ways, in order: each has its Text and the Action it stands for.
function Get-StorageEntries {
    return @(
        @{ Text = 'RAID drive in the controller of this server (Dell PERC, through its iDRAC): show, delete or make one'; Action = 'raid' }
        @{ Text = 'Back to the first page'; Action = 'back' }
    )
}

# Runs the way that was chosen. Returns its exit code.
function Invoke-StorageEntry {
    param($Entry, $Cfg)
    switch ($Entry.Action) {
        'raid' { return (Invoke-RaidPage -Cfg $Cfg) }
    }
    return 0
}

# The page: the list, the way that is chosen, then the list again, until Back. Returns the exit
# code of the last thing that ran. Opened and left again it is no use of the helper (Set-HelperIdle).
function Invoke-StoragePage {
    param($Cfg)
    Set-HelperIdle
    $code = 0
    while (Test-CanAsk) {
        $entries = @(Get-StorageEntries)
        Write-Title 'Storage: a place for the VMs'
        Write-Explain @('Before step 1, and only where it is needed: step 1 lists the places this server has and has one marked.',
            'A RAID drive that is made here is left empty; step 1 then makes the volume for the VMs on it.')
        $pick = Read-Choice -Question 'How is the place made?' -Options @($entries | ForEach-Object { $_.Text })
        if ($pick -lt 0 -or $entries[$pick].Action -eq 'back') { return $code }
        $had = $script:HelperTasks
        $code = Get-HelperPageCode -Was $code -Had $had -Now ([int]@(Invoke-StorageEntry -Entry $entries[$pick] -Cfg $Cfg)[-1])
    }
    return $code
}
