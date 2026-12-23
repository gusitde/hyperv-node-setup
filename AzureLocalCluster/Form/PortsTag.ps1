# The VLAN of the ports for storage, right before a plan is sent. A deployment gives those ports their VLANs itself, and
# Azure takes only ports that carry none: its check AzureLocal_Network_Test_StorageAdapterReadiness refuses every other
# value than 0. But Azure's own test of the storage network, a part of its validation, gives the ports their VLANs and
# leaves them there (seen on real servers, 22 December 2026; Microsoft's guide for the test "Storage Connections" names
# it, with the same remedy as here). So the next validation, and the deployment after a validation that passed, would be
# refused for what the first one left. Tasks 15.3 and 15.4 look at the ports on every server as the last thing before they
# send the plan, and set such a VLAN back to 0. A port that carries none is left alone, and so is a server that is at work:
# once it has a cluster, a virtual switch or a pool, its ports carry what the deployment gave them.

# The names that the local administrator of a server can have while a deployment is prepared, or goes on after it stopped:
# a deployment gives that account another name (Form/Formed.ps1).
$script:FormTagAdministrators = @('Administrator', 'ASBuiltInAdmin')

# The read on a server: the VLAN and the link of each named port, and what shows that the server is at work, or ''. A
# driver that knows no VLAN gives none.
$script:FormTagRead = {
    param([string[]]$Names)
    $work = @()
    if ("$((Get-Service -Name 'ClusSvc' -ErrorAction SilentlyContinue).Status)" -eq 'Running') { $work += 'its cluster service runs' }
    $hyper = Get-Command -Name 'Get-VMSwitch' -ErrorAction SilentlyContinue
    if ($hyper -and @(Get-VMSwitch -ErrorAction SilentlyContinue).Count -gt 0) { $work += 'it has a virtual switch' }
    if (@(Get-StoragePool -IsPrimordial $false -ErrorAction SilentlyContinue).Count -gt 0) { $work += 'it has a storage pool' }
    foreach ($ip in @(Get-NetIPAddress -InterfaceAlias $Names -AddressFamily IPv4 -ErrorAction SilentlyContinue)) {
        if ("$($ip.IPAddress)" -notlike '169.254.*') { $work += "its port $($ip.InterfaceAlias) has the address $($ip.IPAddress)" }
    }
    $one = { param($name)
        $value = @(Get-NetAdapterAdvancedProperty -Name $name -RegistryKeyword 'VLANID' -ErrorAction SilentlyContinue)[0]
        @{ Name = $name; Tag = "$(@($value.RegistryValue)[0])"; Up = ("$((Get-NetAdapter -Name $name -ErrorAction Stop).Status)" -eq 'Up') } }
    @{ Ports = @($Names | ForEach-Object { & $one $_ }); Work = ($work -join ', ') }
}

# The change on a server: the VLAN of the named ports becomes 0. The ports start again, so their links are gone for some
# seconds. A second run changes nothing.
$script:FormTagOff = {
    param([string[]]$Names)
    foreach ($name in $Names) { Set-NetAdapterAdvancedProperty -Name $name -RegistryKeyword 'VLANID' -RegistryValue 0 -ErrorAction Stop }
}

# What a server shows of the named ports: @{ Ports; Work }.
function Get-FormTagRead {
    param($Server, [string[]]$Names)
    return (Invoke-ChapterTwoOnNewServer -Server $Server -Script $script:FormTagRead -Arguments @(, $Names))
}

# The ports of a read that carry a VLAN.
function Get-FormTagged {
    param($Read)
    return @($Read.Ports | Where-Object { "$($_.Tag)" -notin '', '0' })
}

# Looks at the ports until none of them carries a VLAN and each has its link again, for FormWatch.Links seconds. Returns
# '' or what the last look showed.
function Wait-FormTagOff {
    param($Server, [string[]]$Names)
    $said = ''
    for ($gone = 0; $gone -le [int]$script:FormWatch.Links; $gone += 3) {
        if ($gone -gt 0) { Start-Sleep -Seconds 3 }
        $read = Get-FormTagRead -Server $Server -Names $Names
        $said = @(Get-FormTagged -Read $read | ForEach-Object { "$($_.Name) still carries the VLAN $($_.Tag)" })
        $said += @($read.Ports | Where-Object { -not $_.Up } | ForEach-Object { "$($_.Name) has no link" })
        if ($said.Count -eq 0) { return '' }
    }
    return ($said -join ', ')
}

# Takes the VLAN off the named ports of one server, and proves it. $GoesOn: a deployment that stopped goes on; the server
# can be at work since its first part, and then its ports stay as they are and the deployment is sent. Before a first
# deployment a server that is at work stops the task: the ports of such a server are not the wizard's to change.
# Returns true when a VLAN was there.
function Clear-FormServerTag {
    param($Server, [string]$Name, [string[]]$Names, [bool]$GoesOn)
    $read = Get-FormTagRead -Server $Server -Names $Names
    $tagged = @(Get-FormTagged -Read $read)
    if ($tagged.Count -eq 0) { return $false }
    $ports = @($tagged | ForEach-Object { "$($_.Name)" })
    $has = "$($Name): $(@($tagged | ForEach-Object { "$($_.Name) carries the VLAN $($_.Tag)" }) -join ', ')"
    if ($read.Work -and $GoesOn) { Write-ChapterTwoWrapped -Status 'INFO' -Text "$has. It stays: the server is at work ($($read.Work))."; return $true }
    if ($read.Work) { throw "$has, which Azure refuses, and the server is at work ($($read.Work)): the wizard changes no port there. Nothing was sent" }
    $null = Invoke-ChapterTwoOnNewServer -Server $Server -Script $script:FormTagOff -Arguments @(, [string[]]$ports)
    $doubt = Wait-FormTagOff -Server $Server -Names $Names
    if ($doubt) { throw "$has, and it could not be taken away ($doubt after $($script:FormWatch.Links) seconds). Nothing was sent: choose this step again" }
    Write-ChapterTwoWrapped -Status 'OK' -Text "$has. Azure's own test leaves that there, and Azure takes no such port: set back to 0, the links are up."
    return $true
}

# Takes the VLAN off the ports for storage on every server of the plan. A plan without such ports needs nothing, and no
# server is asked. It is the one part of step 15 that changes a setting of a server. The sign-in can wait for a password,
# so Azure is asked after it whether it has taken another plan since the task read the settings ($Was): the ports of a
# server that Azure works on carry what the deployment gave them.
function Clear-FormPortsTag {
    param($Ctx, $Place, $Was, [string[]]$Names, [bool]$GoesOn = $false)
    if (@($Names).Count -eq 0) { return }
    $cleared = 0
    foreach ($server in @($Place.Servers)) {
        $opened = Open-FormServer -Ctx $Ctx -Server $server -Accounts $script:FormTagAdministrators
        Assert-FormUnchanged -Place $Place -Was $Was
        $cleared += [int](Clear-FormServerTag -Server $opened -Name "$($server.name)" -Names $Names -GoesOn $GoesOn)
    }
    if ($cleared -eq 0) { Write-Line 'INFO' 'The ports for storage carry no VLAN, as Azure wants them before it gives them their own.' }
}
