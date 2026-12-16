# The part files of the module AzureLocalCluster: AzureLocalCluster.psm1 loads these and no other.
# The shared parts come from the module HyperVNode, by its own list.
@{
    Parts = @(
        'Flow/DryStep.ps1',
        'Flow/Entry.ps1',
        'Start/Page.ps1',
        'Start/Run.ps1',
        'Steps/Read.ps1'
    )
}
