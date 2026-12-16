# The part files of the module AzureLocalCluster (chapter 2): AzureLocalCluster.psm1 and the first page
# of the wizard load these and no other. The shared parts come from the module HyperVNode, by its own list.
# Written by tools/build_release.py --parts; do not edit it by hand.
@{
    Parts = @(
        'Azure/Rest.ps1',
        'Azure/SignIn.ps1',
        'Directory/Read.ps1',
        'Directory/Rights.ps1',
        'Flow/DryStep.ps1',
        'Flow/Entry.ps1',
        'Give/Accounts.ps1',
        'Give/Directory.ps1',
        'Give/Own.ps1',
        'Give/Record.ps1',
        'Give/Roles.ps1',
        'Give/Subscription.ps1',
        'Give/Verify.ps1',
        'Parameters/Ask.ps1',
        'Parameters/File.ps1',
        'Parameters/Known.ps1',
        'Parameters/Rules.ps1',
        'Parameters/RulesNetwork.ps1',
        'Parameters/Sections.ps1',
        'Parameters/Step.ps1',
        'Requirements/Lines.ps1',
        'Rights/AzureLines.ps1',
        'Rights/AzureStep.ps1',
        'Rights/DirectoryStep.ps1',
        'Rights/Roles.ps1',
        'Start/Page.ps1',
        'Start/Run.ps1',
        'Steps/Read.ps1',
        'Subscription/Read.ps1',
        'Subscription/Step.ps1',
        'Tools/Catalog.ps1',
        'Tools/Install.ps1',
        'Tools/Read.ps1',
        'Tools/Step.ps1',
        'Who/Ask.ps1',
        'Who/People.ps1',
        'Who/Step.ps1'
    )
}
