# Entry 12, "Fix issues": the VMs of the cluster as the helpers see them, and the kinds of issue
# that have a helper. The VMs are read now, on the nodes: the report of phase 4 may be days old.

# The helpers, by their number. Key: what a VM row is tested for (Test-FixRow).
$script:FixKinds = [ordered]@{
    '12.1' = @{ Key = 'compat'; Name = 'Processor compatibility is off' }
    '12.2' = @{ Key = 'mode'; Name = "Processor compatibility is in the cluster's own mode" }
    '12.3' = @{ Key = 'iso'; Name = 'An ISO is attached' }
    '12.4' = @{ Key = 'checkpoint'; Name = 'Checkpoints that a person made' }
}

# True when a VM row has the issue of one helper.
function Test-FixRow {
    param($Row, [string]$Key)
    if ($Key -eq 'compat') { return ("$($Row.Compat)" -eq 'False') }
    if ($Key -eq 'mode') { return ("$($Row.Compat)" -eq 'True' -and "$($Row.Mode)" -eq 'CommonClusterFeatureSet') }
    if ($Key -eq 'iso') { return ([int]$Row.Iso -gt 0) }
    if ($Key -eq 'checkpoint') { return ([int]$Row.Checkpoints -gt 0) }
    return $false
}

# True when a helper can change the VM as it is now. Processor compatibility (12.1, 12.2) changes only
# on a VM that is running or off: a VM that is saved or paused must be started or turned off first.
function Test-FixRowReady {
    param($Row, [string]$Key)
    if ($Key -ne 'compat' -and $Key -ne 'mode') { return $true }
    return (@('Running', 'Off') -contains "$($Row.State)")
}

# One line of the node's answer (Node.ps1, $script:FixReadDo) as a row, or $null when the line is
# not one: nine fields, and an id that is a GUID (the id goes into a command on the node).
function ConvertTo-FixRow {
    param([string]$Line, $Node)
    $f = @("$Line" -split [string][char]9)
    if ($f.Count -ne 9 -or "$($f[1])" -notmatch '\A[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}\z') { return $null }
    return [pscustomobject]@{ Name = "$($f[0])"; Id = "$($f[1])"; State = "$($f[2])"; Version = "$($f[3])"; Compat = "$($f[4])"; Mode = "$($f[5])"
        Iso = [int]"0$($f[6] -replace '\D', '')"; Checkpoints = [int]"0$($f[7] -replace '\D', '')"; OtherCheckpoints = [int]"0$($f[8] -replace '\D', '')"
        Node = "$($Node.Name)"; Fqdn = "$($Node.Fqdn)"; Platform = (Test-PlatformVMName "$($f[0])") }
}

# Reads the VMs of every node that is up and answered. Returns @{ Rows; Unread }: Unread names the
# nodes that could not be read, with the reason. A VM of Azure Local itself is left out.
function Read-FixRows {
    param($Link)
    $out = @{ Rows = @(); Unread = @() }
    foreach ($node in @($Link.Nodes)) {
        if ($node.State -ne 'Up' -or $node.Unasked) { $out.Unread += "$($node.Name) (it is not up, or it did not answer)"; continue }
        try {
            $lines = @(Invoke-FixOnNode -Fqdn "$($node.Fqdn)" -Do $script:FixReadDo)
            $out.Rows += @($lines | ForEach-Object { ConvertTo-FixRow -Line "$_" -Node $node } | Where-Object { $_ -and -not $_.Platform })
        }
        catch { $out.Unread += "$($node.Name) ($(("$($_.Exception.Message)" -split "`r?`n")[0]))" }
    }
    return $out
}

# The VMs that have the issue of one helper and that it can change now, sorted by node and name.
# With -Waiting: those that have the issue and must be started or turned off first.
function Get-FixRowsOf {
    param([object[]]$Rows, [string]$Id, [switch]$Waiting)
    $key = "$($script:FixKinds[$Id].Key)"
    $mine = @($Rows | Where-Object { Test-FixRow -Row $_ -Key $key })
    return @($mine | Where-Object { (Test-FixRowReady -Row $_ -Key $key) -ne [bool]$Waiting } | Sort-Object Node, Name)
}

# The numbers typed for a list of $Count entries: "a" is all of them, else numbers divided by
# commas or blanks. Returns the positions (from 0), each once, in the order of the list; none for
# an answer that names nothing in the list.
function ConvertTo-FixPicks {
    param([string]$Answer, [int]$Count)
    $text = "$Answer".Trim()
    if ($text -ieq 'a') { return @(0..([math]::Max(0, $Count - 1)) | Where-Object { $_ -lt $Count }) }
    $picks = @($text -split '[,\s]+' | Where-Object { $_ -match '\A\d{1,4}\z' } | ForEach-Object { [int]$_ - 1 })
    return @($picks | Where-Object { $_ -ge 0 -and $_ -lt $Count } | Sort-Object -Unique)
}
