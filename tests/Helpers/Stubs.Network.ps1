# Stubs of the Windows network, firewall and DNS cmdlets (global functions with the real parameter names).

function global:Get-NetFirewallRule { [CmdletBinding()] param($Name, [Parameter(ValueFromPipeline = $true)]$InputObject) process { } }
function global:Enable-NetFirewallRule { [CmdletBinding()] param([string]$Name) }
function global:New-NetFirewallRule {
    [CmdletBinding()]
    param([string]$Name, [string]$DisplayName, [string]$Direction, [string]$Protocol, [string]$LocalPort, [string]$Action, [string[]]$Profile)
}
function global:Get-NetFirewallPortFilter { [CmdletBinding()] param([string]$PolicyStore, [string]$Protocol) }
function global:Get-NetFirewallProfile { [CmdletBinding()] param([string]$PolicyStore) }
function global:Get-NetAdapterAdvancedProperty { [CmdletBinding()] param($Name, $RegistryKeyword) }
function global:Get-NetAdapter { [CmdletBinding()] param([switch]$Physical, [switch]$IncludeHidden, $Name) }
function global:Get-NetLbfoTeamMember { [CmdletBinding()] param() }
function global:Test-Connection { [CmdletBinding()] param($ComputerName, $Count, [switch]$Quiet) }
function global:Get-NetIPAddress { [CmdletBinding()] param($InterfaceIndex, $InterfaceAlias, [string]$AddressFamily) }
function global:Get-NetAdapterHardwareInfo { [CmdletBinding()] param() }
function global:Rename-NetAdapter { [CmdletBinding()] param($Name, $NewName) }
function global:Set-NetAdapterAdvancedProperty { [CmdletBinding()] param($Name, $RegistryKeyword, $RegistryValue) }
function global:New-NetIPAddress { [CmdletBinding()] param($InterfaceIndex, $IPAddress, $PrefixLength) }
function global:New-NetRoute { [CmdletBinding()] param($DestinationPrefix, $InterfaceIndex, $NextHop) }
function global:Get-NetIPInterface { [CmdletBinding()] param($InterfaceIndex, $AddressFamily) }
function global:Set-NetIPInterface { [CmdletBinding()] param($InterfaceIndex, $AddressFamily, $Dhcp) }
function global:Get-DnsClientServerAddress { [CmdletBinding()] param($InterfaceIndex, $AddressFamily) }
function global:Set-DnsClientServerAddress { [CmdletBinding()] param($InterfaceIndex, $ServerAddresses) }
function global:Get-NetConnectionProfile { [CmdletBinding()] param() }
function global:Get-NetRoute { [CmdletBinding()] param([string]$DestinationPrefix) }
function global:Test-NetConnection { [CmdletBinding()] param([string]$ComputerName, [int]$Port, [string]$InformationLevel) }
