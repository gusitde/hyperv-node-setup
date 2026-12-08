# Stubs of the Windows system cmdlets: CIM, the server roles, the restart.

function global:Get-CimInstance { [CmdletBinding()] param([string]$ClassName, [string]$Namespace, [string]$ComputerName, [string]$Filter) }
function global:Get-WindowsFeature { [CmdletBinding()] param([string]$Name) }
function global:Install-WindowsFeature { [CmdletBinding()] param([string[]]$Name, [switch]$IncludeManagementTools) }
function global:Restart-Computer { [CmdletBinding()] param([switch]$Force) }
