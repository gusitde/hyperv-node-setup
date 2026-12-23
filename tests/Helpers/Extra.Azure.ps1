# Stand-ins for the commands of Azure (the Az modules) and of Active Directory that chapter 2 calls. They do nothing and
# return nothing: a test that needs an answer mocks the command. They exist so that no test can ever run the real command
# of a module that happens to be installed on the machine of the tests: a real Connect-AzAccount would wait for a person.
# The same holds for the two commands of Windows with which task 9.3 asks DNS and the neighbour table of the server:
# no test asks a real network. ASCII only.

function global:Disable-AzContextAutosave { [CmdletBinding()] param([string]$Scope) }
function global:Update-AzConfig { [CmdletBinding()] param($LoginExperienceV2, $DisplaySurveyMessage, $CheckForUpgrade, [string]$Scope) }
function global:Connect-AzAccount { [CmdletBinding()] param([switch]$UseDeviceAuthentication, [switch]$SkipContextPopulation, [string]$Scope, [string]$Tenant) }
function global:Get-AzContext { [CmdletBinding()] param() }
function global:Set-AzContext { [CmdletBinding()] param([string]$Subscription, [string]$Tenant, [string]$Scope) }
function global:Get-AzSubscription { [CmdletBinding()] param([string]$SubscriptionId, [string]$TenantId) }
function global:Get-AzResourceGroup { [CmdletBinding()] param([string]$Name, [string]$Location) }
function global:Get-AzResourceProvider { [CmdletBinding()] param([switch]$ListAvailable, [string]$ProviderNamespace) }
function global:Get-AzResourceLock { [CmdletBinding()] param([switch]$AtScope, [string]$ResourceGroupName) }
function global:Invoke-AzRestMethod { [CmdletBinding()] param([string]$Method, [string]$Path, [string]$Payload) }
function global:Get-AzAccessToken { [CmdletBinding()] param([string]$TenantId) }
function global:New-AzResourceGroup { [CmdletBinding()] param([string]$Name, [string]$Location, [switch]$Force) }
function global:Register-AzResourceProvider { [CmdletBinding()] param([string]$ProviderNamespace) }
function global:New-AzRoleAssignment { [CmdletBinding()] param($ObjectId, $ObjectType, $RoleDefinitionName, $ResourceGroupName) }
function global:Get-AzADUser { [CmdletBinding()] param([string]$Filter, [string[]]$Select, [switch]$AppendSelected, [switch]$SignedIn) }
function global:Get-ADUser {
    [CmdletBinding()] param([string]$Filter, $Identity, [string[]]$Properties, [string]$Server, $Credential, [string]$SearchBase, [string]$SearchScope)
}
function global:Get-ADDomain { [CmdletBinding()] param([string]$Current) }
function global:Get-ADComputer { [CmdletBinding()] param($Identity, [string]$Filter, [string]$SearchBase, [string]$SearchScope) }
function global:Get-ADOrganizationalUnit {
    [CmdletBinding()] param([string]$Filter, [string]$SearchBase, [string]$SearchScope, $Identity, [string[]]$Properties)
}
function global:New-HciAdObjectsPreCreation { [CmdletBinding()] param($AzureStackLCMUserCredential, [string]$AsHciOUName) }
function global:Get-AzADServicePrincipal { [CmdletBinding()] param([string]$ApplicationId) }
function global:Set-AzKeyVaultSecret { [CmdletBinding()] param([string]$VaultName, [string]$Name, $SecretValue, [string]$ContentType) }
function global:Get-AzKeyVaultSecret { [CmdletBinding()] param([string]$VaultName, [string]$Name) }
function global:Get-ADObject { [CmdletBinding()] param($Identity, [string]$Filter) }
function global:Resolve-DnsName { [CmdletBinding()] param([string]$Name, [string]$Type, [switch]$DnsOnly, [string]$Server, [switch]$QuickTimeout) }
function global:Get-NetNeighbor { [CmdletBinding()] param([string]$IPAddress) }
function global:Find-NetRoute { [CmdletBinding()] param([string]$RemoteIPAddress) }
