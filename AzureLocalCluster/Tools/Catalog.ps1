# The tools that chapter 2 needs on the server the wizard runs on, one row each. A plain Windows Server has none of
# them. Step 20.1 reads them and, after one yes, installs the ones that are missing (Tools/Step.ps1).
#   Kind     gallery: a PowerShell module of Microsoft from the PowerShell Gallery; feature: a Windows feature that
#            brings commands only (no role, no service)
#   Name     the name that Install-Module or Install-WindowsFeature takes
#   Brings   what it is, for the list that the step shows: short, the list must fit a console of 100 columns
#   Need     the entries of chapter 2 that read or work with it
$script:ChapterTwoTools = @(
    @{ Kind = 'gallery'; Name = 'Az.Accounts'; Brings = 'the sign-in to Azure'; Need = 'entries 20, 21, 22, 28, 30' }
    @{ Kind = 'gallery'; Name = 'Az.Resources'; Brings = 'subscriptions, roles, policies'; Need = 'entries 20, 21, 30' }
    @{ Kind = 'gallery'; Name = 'Az.KeyVault'; Brings = 'the vault for the cluster''s secrets'; Need = 'entries 20, 22' }
    @{ Kind = 'gallery'; Name = 'Az.Storage'; Brings = 'the storage account of the witness'; Need = 'entries 20, 22' }
    @{ Kind = 'gallery'; Name = 'AzStackHci.EnvironmentChecker'; Brings = 'the readiness checker of Microsoft'; Need = 'entries 20, 26' }
    @{ Kind = 'feature'; Name = 'RSAT-AD-PowerShell'; Brings = 'Active Directory commands'; Need = 'entries 20, 21, 22, 30' }
    @{ Kind = 'feature'; Name = 'RSAT-ADDS-Tools'; Brings = 'dsacls: rights in Active Directory'; Need = 'entries 20, 21' }
    @{ Kind = 'feature'; Name = 'RSAT-DNS-Server'; Brings = 'DNS zone and record commands'; Need = 'entries 20, 22, 30' }
)

# The oldest NuGet provider that Install-Module works with, and the gallery that the modules come from.
$script:ChapterTwoNuGet = '2.8.5.201'
$script:ChapterTwoGallery = 'PSGallery'
