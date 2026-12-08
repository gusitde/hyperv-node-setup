# Helpers of the disk, volume, firewall, VM and restart tests (T25, part 3). ASCII only.

# Extra mocks of these tests, called in BeforeEach after Install-HVMocks.
# Restart-Computer also leaves a marker in the console text, so that a test can tell what was printed before it.
function global:Install-HVMocksExtraDisks {
    Mock Restart-Computer { Add-HVCall 'Restart-Computer'; [void]$global:HVConsole.Add('<<Restart-Computer>>') }
}

# The role runs but its PowerShell commands are missing (state NoModule). Installing Hyper-V-PowerShell brings them back.
function global:Set-HVNoModule {
    Hide-HVCommand 'Remove-VMSwitch'
    Mock Install-WindowsFeature {
        Add-HVCall 'Install-WindowsFeature'
        Add-HVCall ('Install-WindowsFeature:' + (@($Name) -join ','))
        $global:HVHidden = ''
        [pscustomobject]@{ Success = $true; RestartNeeded = 'No' }
    }
}

# A firewall rule as Get-NetFirewallPortFilter gives it: the filter with its rule inside (the mock of
# Get-NetFirewallRule hands the rule back from the filter).
function global:New-HVPortFilter {
    param($Port, [string]$Action = 'Allow', [string]$Enabled = 'True', [string]$Direction = 'Inbound', [string]$Profile = 'Any')
    $rule = [pscustomobject]@{ Enabled = $Enabled; Direction = $Direction; Action = $Action; Profile = $Profile }
    return [pscustomobject]@{ LocalPort = $Port; Rule = $rule }
}

# A network connection profile of the world.
function global:New-HVNetProfile {
    param([string]$Category, [string]$Alias = 'Port1', [int]$Index = 5)
    return [pscustomobject]@{ NetworkCategory = $Category; InterfaceAlias = $Alias; InterfaceIndex = $Index }
}

# The product's own Test-InboundPortOpen (the cluster mocks replace it), as Test-InboundPortOpenReal.
function global:Import-HVRealPortTest {
    $m = [regex]::Match((Get-HVSourceText), '(?s)function Test-InboundPortOpen \{.*?\r?\n\}\r?\n')
    if (-not $m.Success) { throw 'Test-InboundPortOpen was not found in the code' }
    . ([scriptblock]::Create($m.Value.Replace('function Test-InboundPortOpen', 'function global:Test-InboundPortOpenReal')))
}
