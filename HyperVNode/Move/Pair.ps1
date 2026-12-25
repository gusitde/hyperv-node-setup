# A pair of two editions: this server and a node of the cluster run Windows Server on one side and
# Azure Local on the other. Windows never moves a VM directly between them (Move/CopyPlan.ps1): such
# VMs move by copy, with the signed-in account's own rights on each side (the administrators' share
# of the node, Hyper-V and cluster commands with -ComputerName or -Cluster: one hop each). A move by
# copy needs no constrained delegation, so step 2 is not needed for such a pair. The edition is told
# by its number (Win32_OperatingSystem.OperatingSystemSKU), never by its name: the name is written
# in the language of Windows, the number is the same in every language.

# The edition number of Azure Local (its name: Microsoft Azure Stack HCI).
$script:AzureLocalSku = '406'

# The INFO line of step 5 when a node that it uses and this server are such a pair.
$script:MoveEditionsLinkLine = ('This server and the cluster run two editions of Windows (Windows Server and Azure Local): VMs move between them ' +
    'by copy, with the rights of your own account on each side. Step 2 is not needed for that.')

# The INFO line of the path proof for such a pair: the editions say how the pair moves a VM, Hyper-V is not asked.
$script:MoveEditionsCopyLine = ('This server and the cluster run two editions of Windows (Windows Server and Azure Local), and Windows does not ' +
    'move a VM directly between them. VMs are moved by copy here: shut down, copied, registered with the same identity.')

# Why such a pair needs no delegation, in the words of a row (the readiness list, the check of rights).
$script:MoveEditionsNoLink = 'constrained delegation is not needed: VMs move by copy between this server and the cluster (two editions of Windows)'

# The INFO line of step 2 when this server and every node of the cluster are such a pair.
$script:LinkEditionsLine = ('This server and the cluster run two editions of Windows (Windows Server and Azure Local): VMs move between them by ' +
    'copy, and step 2 is not needed for that. Step 2 is only needed where Hyper-V moves VMs directly; it can still be run.')

# The edition number of this server's Windows, as text ('' when it cannot be read).
function Get-MoveHostSku {
    try { return "$((@(Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop) | Select-Object -First 1).OperatingSystemSKU)" }
    catch { return '' }
}

# True when two edition numbers make a pair of two editions: both were read, and exactly one of
# them is Azure Local.
function Test-MoveTwoEditions {
    param([string]$HostSku, [string]$NodeSku)
    if ($HostSku -notmatch '\A\d{1,9}\z' -or $NodeSku -notmatch '\A\d{1,9}\z') { return $false }
    return (($HostSku -eq $script:AzureLocalSku) -ne ($NodeSku -eq $script:AzureLocalSku))
}

# Marks each node of a link that makes a pair of two editions with this server (its TwoEditions),
# and keeps this server's edition number in the link (HostSku). A node whose facts could not be read
# is never such a pair; this server is read only when the facts of a node were.
function Set-ClusterLinkEditions {
    param($Link)
    $read = @($Link.Nodes | Where-Object { $_ -and $_.Facts.Known })
    if ($read.Count -eq 0) { return }
    $Link.HostSku = Get-MoveHostSku
    foreach ($node in $read) { $node.TwoEditions = Test-MoveTwoEditions -HostSku $Link.HostSku -NodeSku "$($node.Facts.Sku)" }
}

# True when every node of a link makes a pair of two editions with this server: between this server
# and the cluster VMs then move by copy only, and step 2 is not needed for them.
function Test-ClusterLinkTwoEditions {
    param($Link)
    $nodes = @($Link.Nodes | Where-Object { $_ })
    return ($nodes.Count -gt 0 -and @($nodes | Where-Object { -not $_.TwoEditions }).Count -eq 0)
}

# True when a run moves by copy for all that the editions say: every node of the link, or every node
# that the run works with, makes a pair of two editions with this server, or a marked VM is on a node
# that does. A node that does not answer decides nothing: the run works without it. Asked for a run
# without a proof of the path: the proof notes the method otherwise.
function Test-MoveRunCopy {
    param($Run, [object[]]$Rows)
    if ($Run.Link -and (Test-ClusterLinkTwoEditions -Link $Run.Link)) { return $true }
    if (Test-ClusterLinkTwoEditions -Link @{ Nodes = $Run.Nodes }) { return $true }
    $two = @($Run.Nodes | Where-Object { $_ -and $_.TwoEditions } | ForEach-Object { "$($_.Name)" })
    return (@($Rows | Where-Object { $_ -and $two -contains "$($_.computer)" }).Count -gt 0)
}

# The copy plan of a VM between this server and a node that make such a pair. Hyper-V is not asked:
# without the delegation of step 2 it could not even be asked, and it moves no VM directly between
# two editions. The plan is checked by what the wizard reads itself (Set-MoveCopyPlan); Compared
# stays unset, as Hyper-V did not answer.
function Set-MoveEditionsPlan {
    param($Plan)
    Set-MoveCopyPlan -Plan $Plan
    $Plan.Compared = $false
}
