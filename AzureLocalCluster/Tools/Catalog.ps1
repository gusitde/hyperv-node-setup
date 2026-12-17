# The tools that chapter 2 needs on the server the wizard runs on, one row each. A plain Windows Server has none of
# them. Task 7.1 reads them and, after one yes, installs the ones that are missing (Tools/Step.ps1).
#   Kind     gallery: a PowerShell module of Microsoft from the PowerShell Gallery; feature: a Windows feature that
#            brings commands only (no role, no service)
#   Name     the name that Install-Module or Install-WindowsFeature takes
#   Brings   what it is, for the list that the task shows: short, the list must fit a console of 100 columns
#   Need     the steps of chapter 2 that read or work with it
$script:ChapterTwoTools = @(
    @{ Kind = 'gallery'; Name = 'Az.Accounts'; Brings = 'the sign-in to Azure'; Need = 'steps 7, 8, 9, 15, 17' }
    @{ Kind = 'gallery'; Name = 'Az.Resources'; Brings = 'subscriptions, roles, policies'; Need = 'steps 7, 8, 15, 17' }
    @{ Kind = 'gallery'; Name = 'Az.KeyVault'; Brings = 'the vault for the cluster''s secrets'; Need = 'steps 7, 9, 15' }
    @{ Kind = 'gallery'; Name = 'Az.Storage'; Brings = 'the storage account of the witness'; Need = 'steps 7, 9' }
    @{ Kind = 'gallery'; Name = 'AzStackHci.EnvironmentChecker'; Brings = 'the readiness checker of Microsoft'; Need = 'steps 7, 13' }
    @{ Kind = 'gallery'; Name = 'AsHciADArtifactsPreCreationTool'; Brings = 'the unit and account in AD'; Need = 'steps 15' }
    @{ Kind = 'feature'; Name = 'RSAT-AD-PowerShell'; Brings = 'Active Directory commands'; Need = 'steps 7, 8, 9, 17' }
    @{ Kind = 'feature'; Name = 'RSAT-DNS-Server'; Brings = 'DNS zone and record commands'; Need = 'steps 7, 9, 17' }
)

# The oldest NuGet provider that Install-Module works with, and the gallery that the modules come from.
$script:ChapterTwoNuGet = '2.8.5.201'
$script:ChapterTwoGallery = 'PSGallery'
