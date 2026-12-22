# Task 13.7, what may be sent to a switch. A change holds nothing but lines of the storage ports and the storage VLAN of
# that switch: no line of the switch as a whole (a policy, a class, a map, "system qos") is ever part of it, and no
# VLAN or port that was there before is removed. It is made of blocks, one for each VLAN and each port, so that each
# line is typed inside its own port (Switch/Send.ps1), and of each line is known which line takes it back. Before
# anything is sent, what the switch showed is saved to a file with the lines and the lines that take them back.

# One block of a change: @{ Enter; Place; Vlan; Send; Undo }. Enter is the line that opens it, Place where the switch must
# stand after that line (Test-SwitchPlace), Vlan the number of a VLAN that the block makes (0 for a port), Send its
# lines and Undo, one for one, the lines that take them back.
function Get-SwitchBlock {
    param([string]$Place, [int]$Vlan = 0, [object[]]$Rows = @())
    return @{ Enter = "interface $($Place -replace '\A(ethernet|vlan)', '$1 ')"; Place = $Place; Vlan = $Vlan
        Send = @($Rows | ForEach-Object { $_.Judged.Send }); Undo = @($Rows | ForEach-Object { $_.Judged.Undo }) }
}

# The change of one switch, from the rows of its ports: @{ Blocks; Send; Undo }. The blocks make the storage VLAN first and
# then set each port. Send and Undo are the same lines as a person would type them, for the console and the file: Undo
# takes the ports back first, each from its last line to its first. Only a row whose judgement names a line of the
# port or its VLAN is part of it.
function Get-SwitchChange {
    param([object[]]$Rows)
    $mine = @($Rows | Where-Object { "$($_.Judged.Fix)" -eq 'port' })
    $blocks = @($mine | Where-Object { $_.Judged.Vlan } | ForEach-Object { [int]$_.Judged.Vlan } | Sort-Object -Unique | ForEach-Object {
            Get-SwitchBlock -Place "vlan$_" -Vlan $_ })
    $ports = @($mine | Where-Object { -not $_.Judged.Vlan })
    foreach ($port in @($ports | ForEach-Object { "$($_.SwitchPort)" } | Select-Object -Unique)) {
        $blocks += Get-SwitchBlock -Place $port -Rows @($ports | Where-Object { "$($_.SwitchPort)" -eq $port })
    }
    $change = @{ Blocks = $blocks; Send = @(); Undo = @() }
    foreach ($block in $blocks) { $change.Send += @($block.Enter) + @($block.Send) + @('exit') }
    foreach ($block in @($blocks | Where-Object { -not $_.Vlan })) {
        $back = @($block.Undo)
        [array]::Reverse($back)
        $change.Undo += @($block.Enter) + $back + @('exit')
    }
    $change.Undo += @($blocks | Where-Object { $_.Vlan } | ForEach-Object { "no $($_.Enter)" })
    return $change
}

# The path of a file about one switch, next to the script: its name and its address stand in it, so that two switches
# of the same name have a file each.
function Get-SwitchFilePath {
    param($Switch, [string]$What)
    return (Get-OutputPath -Name "HyperV-Node.switch-$("$($Switch.Name)-$($Switch.Address)" -replace '[^A-Za-z0-9.-]', '_')-$What.txt")
}

# How a line of the console names such a file: its name alone, which fits on one line, and where it is.
function Get-SwitchFileSaid {
    param([string]$Path)
    return "$(Split-Path -Leaf $Path), next to the script"
}

# Where a person finds the lines that take back by hand what a send can have left on its switch.
function Get-SwitchByHand {
    param($Sent)
    return "The lines to take them back by hand are in $(Get-SwitchFileSaid -Path $Sent.File)."
}

# Saves what belongs to a change of one switch, before it is sent: what the switch showed, the lines that will be sent
# and the lines that take them back, each under its own heading. Returns the path. The file holds no password: the
# wizard never has one. Without the file nothing is sent: a file that cannot be written throws, and the task says both.
function Save-SwitchBefore {
    param($Switch, $Change)
    $stamp = [DateTime]::UtcNow.ToString('yyyyMMdd-HHmmss')
    $path = Get-SwitchFilePath -Switch $Switch -What "before-$stamp"
    $lines = @("# $($Switch.Name) at $($Switch.Address), before task 13.7 sent anything ($stamp UTC).", '# What the switch showed:')
    $lines += @("$($Switch.Read.Text)" -split "`n")
    $lines += @('', '# The lines that task 13.7 sends (after "configure terminal"):') + @($Change.Send)
    $lines += @('', '# The lines that take them back (after "configure terminal"; the VLAN only when no port is in it):') + @($Change.Undo)
    try { [System.IO.File]::WriteAllLines($path, [string[]]$lines) }
    catch { throw "nothing was sent to $($Switch.Name): the file with its settings could not be written ($($_.Exception.GetBaseException().Message))" }
    return $path
}
