# The part files of the module AzureLocalCluster (chapter 2): AzureLocalCluster.psm1 and the first page
# of the wizard load these and no other. The shared parts come from the module HyperVNode, by its own list.
# Written by tools/build_release.py --parts; do not edit it by hand.
@{
    Parts = @(
        'Flow/DryStep.ps1',
        'Flow/Entry.ps1',
        'Start/Page.ps1',
        'Start/Run.ps1',
        'Steps/Read.ps1',
        'Tools/Catalog.ps1',
        'Tools/Install.ps1',
        'Tools/Read.ps1',
        'Tools/Step.ps1'
    )
}
