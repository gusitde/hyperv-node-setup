@{
    RootModule        = 'HyperVNode.psm1'
    ModuleVersion     = '2.1.0'
    GUID              = '6f0a6a43-2b0e-4a8e-9a55-1d7b5c2e4f10'
    Author            = 'hyperv-node-setup'
    Description       = 'Turns a Dell server into a Hyper-V node, links it with an Azure Local cluster and sizes the move. Started by Setup-HyperVNode.ps1.'
    PowerShellVersion = '5.1'
    FunctionsToExport = @('Start-HyperVNode')
    CmdletsToExport   = @()
    VariablesToExport = @()
    AliasesToExport   = @()
}
