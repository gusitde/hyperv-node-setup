@{
    RootModule        = 'AzureLocalCluster.psm1'
    ModuleVersion     = '2.8.0'
    GUID              = '3d0c7a52-8e41-4b7f-9c26-5a1e7d0b9f31'
    Author            = 'hyperv-node-setup'
    Description       = 'Chapter 2 of the kit: free one node of the old cluster, build the new Azure Local cluster on it, bring the others over. Started by Setup-AzureLocalCluster.ps1.'
    PowerShellVersion = '5.1'
    FunctionsToExport = @('Start-AzureLocalCluster')
    CmdletsToExport   = @()
    VariablesToExport = @()
    AliasesToExport   = @()
}
