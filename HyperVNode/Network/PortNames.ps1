# Step 1.1: every physical port is renamed Port1 ... PortN.

# A port name held by an adapter that is not a port (a virtual card, a USB card, or a card that is
# no longer present): that port keeps its present name. Returns the warnings.
function Set-PortRenameHolds {
    param([object[]]$Plan)
    $warn = @()
    $cards = @($Plan | ForEach-Object { $_.Card })
    $others = @(Get-NetAdapter -IncludeHidden -ErrorAction SilentlyContinue | Where-Object { $cards -notcontains "$($_.InterfaceDescription)" })
    foreach ($r in @($Plan | Where-Object { $_.Current -ne $_.Target })) {
        $holder = @($others | Where-Object { "$($_.Name)" -eq $r.Target }) | Select-Object -First 1
        if (-not $holder) { continue }
        $warn += "$($r.Current) keeps its name: '$($r.Target)' is held by '$($holder.InterfaceDescription)' (not a port, or no longer present; " +
            'to free the name: Device Manager > View > Show hidden devices, then uninstall that greyed-out adapter)'
        $r.Target = $r.Current
    }
    return $warn
}

function Get-PortMapPath {
    return (Get-OutputPath -Name 'HyperV-Node.port-names.json')
}

# The old and new names of the renamed ports (Old, New, Mac, Card, At), kept next to the script.
function Read-PortNameMap {
    $path = Get-PortMapPath
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return @() }
    # The inner parentheses unroll the array: Windows PowerShell 5.1's ConvertFrom-Json hands a JSON array on as one object.
    try { return @((Get-Content -LiteralPath $path -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json)) } catch { return @() }
}

function Save-PortNameMap {
    param([object[]]$Rows)
    $map = @(Read-PortNameMap)
    $renamed = @($Rows | Where-Object {
            $_.Old -and $_.Old -notlike 'HVTmp-*' -and $_.Target -notlike 'HVTmp-*' -and $_.Current -eq $_.Target -and $_.Old -ne $_.Target })
    foreach ($r in $renamed) {
        $map = @($map | Where-Object { "$($_.Mac)" -ne $r.Mac }) +
            @([pscustomobject]@{ Old = $r.Old; New = $r.Target; Mac = $r.Mac; Card = $r.Card; At = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss') })
    }
    $path = Get-PortMapPath
    try {
        ConvertTo-Json -InputObject @($map) -Depth 3 | Set-Content -LiteralPath $path -Encoding UTF8 -ErrorAction Stop
        Write-Line 'INFO' "Old and new port names are kept in $path"
    }
    catch { Write-Line 'WARN' "The old and new port names could not be saved in $path ($($_.Exception.Message))." }
}

# A port that could not get its new name gets its old name back, unless that was a temporary name
# of an earlier run. The row keeps the name the port really has.
function Undo-PortRename {
    param($Row)
    if ($Row.Old -notlike 'HVTmp-*') {
        try { Rename-NetAdapter -Name $Row.Current -NewName $Row.Old -ErrorAction Stop; $Row.Current = $Row.Old } catch { $null = $_ }
    }
}

# Renames in two passes through a temporary name, so that two ports can swap names. A port that
# cannot be renamed keeps (or gets back) its old name with a warning; nothing else is stopped.
function Rename-Ports {
    param([object[]]$Plan)
    $warn = @()
    $todo = @($Plan | Where-Object { $_.Current -ne $_.Target })
    foreach ($r in $todo) { $r.Old = $r.Current }
    foreach ($r in $todo) {
        $tmp = 'HVTmp-' + $r.Number
        if ($r.Current -eq $tmp) { continue }
        try { Rename-NetAdapter -Name $r.Current -NewName $tmp -ErrorAction Stop; $r.Current = $tmp }
        catch { $warn += "$($r.Current) keeps its name ($($_.Exception.Message))"; $r.Target = $r.Current }
    }
    foreach ($r in @($todo | Where-Object { $_.Current -ne $_.Target })) {
        try { Rename-NetAdapter -Name $r.Current -NewName $r.Target -ErrorAction Stop; $r.Current = $r.Target }
        catch {
            $why = $_.Exception.Message
            Undo-PortRename -Row $r
            $warn += "$($r.Old) could not be named $($r.Target) ($why); it is named $($r.Current)"
            $r.Target = $r.Current
        }
    }
    Save-PortNameMap -Rows $todo
    return $warn
}
