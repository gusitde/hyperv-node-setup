# Stubs of the Windows system cmdlets: CIM, the server roles, the restart.

function global:Get-CimInstance {
    [CmdletBinding()]
    param([string]$ClassName, [string]$Namespace, [string]$ComputerName, [string]$Filter, [ValidateNotNullOrEmpty()][object[]]$CimSession)
}
function global:New-CimSession {
    [CmdletBinding()]
    param([string[]]$ComputerName, [string]$Authentication, $Credential, [string]$CertificateThumbprint, [string]$Name, [uint32]$OperationTimeoutSec,
        [uint32]$Port, $SessionOption, [switch]$SkipTestConnection)
}
function global:Remove-CimSession {
    [CmdletBinding()]
    param([ValidateNotNullOrEmpty()][object[]]$CimSession, [string[]]$ComputerName, [uint32[]]$Id, [guid[]]$InstanceId, [string[]]$Name)
}
# -Name takes several names, as the command of Windows does: step 20.1 of chapter 2 reads its features in one call.
function global:Get-WindowsFeature { [CmdletBinding()] param([string[]]$Name) }
function global:Install-WindowsFeature { [CmdletBinding()] param([string[]]$Name, [switch]$IncludeManagementTools) }
function global:Restart-Computer { [CmdletBinding()] param([switch]$Force) }
