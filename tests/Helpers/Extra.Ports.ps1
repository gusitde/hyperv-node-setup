# Helpers of the tests of the ports, the VLANs and the marking (Network.Port*, Phase1.Ports*, Wizard.Ports, ...). ASCII only.

# The hardware data (PCI place) of one card, as Get-NetAdapterHardwareInfo gives it. -Dev may be left out (a card with an empty field).
function global:New-HVHwRow {
    param([string]$Desc, [int]$Bus, $Dev = 0, [int]$Fn = 0)
    $row = [pscustomobject]@{ InterfaceDescription = $Desc; SegmentNumber = 0; BusNumber = $Bus; DeviceNumber = $Dev; FunctionNumber = $Fn }
    if ($null -eq $Dev) { $row.PSObject.Properties.Remove('DeviceNumber') }
    return $row
}

# The two ports still under their Windows names (Ethernet 1 and 2): the renaming has to be done.
function global:Set-HVOldNames {
    $W = $global:HVWorld
    $W.Adapters = @((New-HVNic -Name 'Ethernet 1' -Index 5 -Desc 'Intel X710 #1' -Mac '00-11-22-33-44-01'),
        (New-HVNic -Name 'Ethernet 2' -Index 6 -Desc 'Intel X710 #2' -Mac '00-11-22-33-44-02'))
}

# A third port (Port3) in the world, behind the other two in the PCI order.
function global:Add-HVThirdPort {
    $W = $global:HVWorld
    $W.Adapters = @($W.Adapters) + (New-HVNic -Name 'Port3' -Index 7 -Desc 'Intel X710 #3' -Mac '00-11-22-33-44-03')
    $W.HwInfo = @($W.HwInfo) + (New-HVHwRow -Desc 'Intel X710 #3' -Bus 1 -Dev 0 -Fn 2)
}

# The name that the adapter of one card has now.
function global:Get-HVNameOfCard {
    param([string]$Card)
    return (@($global:HVWorld.Adapters | Where-Object { $_.InterfaceDescription -eq $Card }))[0].Name
}

# The settings of a phase 1 run: the ISO is a real file in the test folder; -Extra adds or replaces settings.
function global:New-HVPortsCfg {
    param([hashtable]$Extra = @{})
    $iso = New-HVIso -Dir (Get-HVFolder)
    return (New-HVCfg -Extra (@{ IsoPath = $iso } + $Extra))
}

# Phase 1 in a session that can ask and says yes to every question: returns the exit code.
function global:Invoke-HVPortsPhase {
    param([hashtable]$Extra = @{})
    Set-HVDefaultAnswer 'yes'
    return (Get-HVExit (Invoke-PhaseSetup -Cfg (New-HVPortsCfg -Extra $Extra)))
}

# Phase 1 in a session that cannot ask (the dry run): returns the exit code.
function global:Invoke-HVPortsDry {
    param([hashtable]$Extra = @{})
    Set-HVCanAsk $false
    return (Get-HVExit (Invoke-PhaseSetup -Cfg (New-HVPortsCfg -Extra $Extra)))
}

# The saved map of old and new port names, as objects.
function global:Read-HVPortMap { return @(Get-Content -LiteralPath (Get-PortMapPath) -Raw | ConvertFrom-Json) }

# The settings whose question was printed in the last run, in the order of the console (the line is two spaces and the Ask text).
function global:Get-HVAskedKeys {
    $keys = @()
    foreach ($line in @($global:HVConsole)) {
        $hit = @(Get-HVAskOrder | Where-Object { "$line" -eq ('  ' + (Get-SettingSpec $_).Ask) })
        if ($hit.Count -gt 0) { $keys += $hit[0] }
    }
    return $keys
}

# Extra mocks of these tests, called in BeforeEach after Install-HVMocks.
# -Marked, -Shown, -Cancelled: Show-MarkDialog answers as a window would.
# -ModuleBack: installing Hyper-V-PowerShell brings back the command that Hide-HVCommand hid (as the real feature does).
function global:Install-HVMocksExtraPorts {
    param([int[]]$Marked = @(), [bool]$Shown = $true, [bool]$Cancelled = $false, [switch]$ModuleBack)
    $global:HVDialogAnswer = @{ Indexes = $Marked; Shown = $Shown; Cancelled = $Cancelled }
    Mock Show-MarkDialog { Add-HVCall 'Show-MarkDialog'; $global:HVDialogAnswer }
    if (-not $ModuleBack) { return }
    Mock Install-WindowsFeature {
        Add-HVCall 'Install-WindowsFeature'
        Set-HVFeatureInstalled -Name $Name
        if (@($Name) -contains 'Hyper-V-PowerShell') { $global:HVHidden = '' }
        [pscustomobject]@{ Success = $true; RestartNeeded = $global:HVWorld.RestartNeeded }
    }
}

# A finished host whose switch was made by an earlier run that stopped half way: Port1 still carries driver VLAN 20, the host has a
# card on the switch with an address and a gateway. Call after Add-HVEndState.
function global:Set-HVHalfDoneVlanMove {
    $W = $global:HVWorld
    $W.Vlan = @{ Port1 = '20' }
    $W.HostCards = @([pscustomobject]@{ Name = 'ExtSwitch' })
    $card = New-HVNic -Name 'vEthernet (ExtSwitch)' -Index 99 -Desc 'Hyper-V Virtual Ethernet Adapter' -Mac '00-15-5D-00-00-99' -Pnp 'ROOT\VMS_MP'
    $W.VirtAdapters = @($card)
    $W.IPs = @($W.IPs) + [pscustomobject]@{ IPAddress = '10.10.50.5'; InterfaceIndex = 99 }
    $W.Routes = @($W.Routes) + [pscustomobject]@{ InterfaceIndex = 99; NextHop = '10.10.50.1'; RouteMetric = 10 }
}
