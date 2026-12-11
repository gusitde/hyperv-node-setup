# What the wizard needs (HyperVNode/Prereq): stand-ins for the reads of the features, of the listed modules, of the
# programs and of a module import, so that no test reads the machine it runs on. Install-HVMocks calls
# Install-HVMocksPrereq. ASCII only.
#   $global:HVPrereqFeatures   the install state of each feature; $null: from the world (FeatureState)
#   $global:HVPrereqListed     the version PowerShell lists for a module, by name ('' or none: not listed)
#   $global:HVPrereqMissing    the programs that are not in their folder
#   $global:HVPrereqImportFail an exception that Import-Module throws; $null: the import works

function global:Get-HVPrereqFeatures {
    if ($null -ne $global:HVPrereqFeatures) { return $global:HVPrereqFeatures }
    $state = "$($global:HVWorld.FeatureState)"
    return @{ 'Hyper-V' = $state; 'Hyper-V-PowerShell' = $state; 'RSAT-Clustering-PowerShell' = 'Installed' }
}

function global:Install-HVMocksPrereq {
    $global:HVPrereqFeatures = $null
    $global:HVPrereqListed = @{}
    $global:HVPrereqMissing = @()
    $global:HVPrereqImportFail = $null
    Mock Read-PrereqFeatures { Get-HVPrereqFeatures }
    Mock Get-PrereqListedModule { "$($global:HVPrereqListed[$Name])" }
    Mock Read-PrereqProgram { @{ There = (@($global:HVPrereqMissing) -notcontains $Name); Version = '10.0.20348.1' } }
    Mock Import-Module { if ($global:HVPrereqImportFail) { throw $global:HVPrereqImportFail } } -ParameterFilter {
        $global:HVPrereqModuleNames -contains "$Name" }
}

# The modules of the catalog (HyperVNode/Prereq/Catalog.ps1): only their import is a stand-in.
$global:HVPrereqModuleNames = @('Storage', 'NetAdapter', 'NetTCPIP', 'DnsClient', 'NetSecurity', 'NetConnection', 'CimCmdlets', 'ServerManager',
    'Dism', 'Hyper-V', 'FailoverClusters')
