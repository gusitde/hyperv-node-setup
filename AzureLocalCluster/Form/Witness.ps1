# The witness of a cluster that starts with two servers: a storage account of Azure, made as Microsoft's template for a
# deployment makes it. When the two servers lose each other, the witness says which of them goes on; without one the
# whole cluster stops as soon as either server fails. The cluster signs in to the account with its access key, and the
# deployment reads that key from a third secret in the vault. A cluster that starts with one server has no witness:
# step 16 gives it one when the second server joins. This part reads the account, makes it and takes its key; the task
# is Form/AzureStep.ps1.

# The path of the account in Azure, or of something below it ($More).
function Get-FormWitnessPath {
    param($Place, [string]$More = '')
    return "$($Place.Scope)/providers/Microsoft.Storage/storageAccounts/$($Place.Witness)$($More)?api-version=2023-05-01"
}

# The account as Azure has it: @{ There; State; Doubt }, or $null for a cluster without a witness. State: as for the
# vault (Get-FormVault). Doubt: why an account that is there cannot be the witness, or ''.
function Get-FormWitness {
    param($Place)
    if (-not "$($Place.Witness)") { return $null }
    $at = @{ Subscription = "$($Place.Subscription)"; Group = "$($Place.Group)"; Name = "$($Place.Witness)" }
    $witness = @{ There = $false; State = (Get-ChapterTwoAzureNameState @at -Kind 'storage'); Doubt = '' }
    if ($witness.State -ne 'ours') { return $witness }
    $witness.There = $true
    $facts = Get-ChapterTwoStorageFacts @at
    if (-not $facts.Keys) { $witness.Doubt = 'it refuses a call with its access key, and the witness signs in with that key' }
    elseif ($facts.Closed) { $witness.Doubt = "$($facts.Closed)" }
    return $witness
}

# Throws when the account cannot be the witness: somebody else holds its name, or it lets the cluster not in.
function Assert-FormWitness {
    param($Place, $Witness)
    if (-not $Witness) { return }
    $name = "$($Place.Witness)"
    if ($Witness.State -eq 'taken') { throw "the name $name is taken in Azure by another storage account. Task 9.2 names another. Nothing is made" }
    if ($Witness.Doubt) { throw "the storage account $name cannot be the witness: $($Witness.Doubt). Task 9.2 names another. Nothing is made" }
}

# Makes the account when it is not there, with the settings of Microsoft's template (HTTPS alone, TLS 1.2 or newer), and
# waits until Azure says that it is ready. Nothing in it can be read without a sign-in. It is noted in the record of
# what was made. It is one of the places of step 15 that change Azure.
function Initialize-FormWitness {
    param($Place, $Step, [string]$By)
    $name = "$($Place.Witness)"
    $now = Get-FormWitness -Place $Place
    Assert-FormWitness -Place $Place -Witness $now
    if ($now.There) { Write-Line 'INFO' "is there already: the storage account $name"; return }
    $properties = [ordered]@{ supportsHttpsTrafficOnly = $true; minimumTlsVersion = 'TLS1_2'; allowBlobPublicAccess = $false
        allowSharedKeyAccess = $true; publicNetworkAccess = 'Enabled' }
    $body = [ordered]@{ location = "$($Place.Region)"; kind = 'StorageV2'; sku = @{ name = 'Standard_LRS' }; properties = $properties }
    $path = Get-FormWitnessPath -Place $Place
    $null = Send-FormRequest -Method 'PUT' -Path $path -Body ($body | ConvertTo-Json -Depth 6 -Compress) -What "the storage account $name"
    Add-ChapterTwoGiven -What 'witness' -Name $name -Where "resource group $($Place.Group)" -By $By
    if (-not (Wait-FormWitness -Path $path)) { throw "the storage account $name is not ready 3 minutes after Azure took it: choose this step again" }
    $Step.Data.Made = @($Step.Data.Made) + @("the storage account $name")
    Write-Line 'OK' "made: the storage account $name, for the witness"
}

# True when Azure says within three minutes that the new account is ready. Azure answers for some seconds that it is
# not there yet: such a look is no failure, and neither is one that Azure does not answer.
function Wait-FormWitness {
    param([string]$Path)
    foreach ($try in 1..36) {
        $state = ''
        try { $state = "$((Get-ChapterTwoAzureJson -Path $Path).properties.provisioningState)" } catch { $state = '' }
        if ($state -eq 'Succeeded') { return $true }
        Start-Sleep -Seconds 5
    }
    return $false
}

# The first access key of the account as the deployment reads it from the vault: the key in base64, as Microsoft's
# template writes it. The key is never shown, logged or kept outside the vault.
function Get-FormWitnessSecret {
    param($Place)
    $what = "the access key of the storage account $($Place.Witness)"
    $answer = Invoke-AzRestMethod -Method POST -Path (Get-FormWitnessPath -Place $Place -More '/listKeys') -ErrorAction Stop
    if ([int]$answer.StatusCode -ne 200) { throw "Azure does not give $what (it answered $($answer.StatusCode)): $(Get-FormAzureWhy -Answer $answer)" }
    $key = "$(@(("$($answer.Content)" | ConvertFrom-Json).keys)[0].value)"
    if (-not $key) { throw "Azure gives no value for $what" }
    $coded = [Convert]::ToBase64String([System.Text.Encoding]::UTF8.GetBytes($key))
    $key = $null
    return (ConvertTo-SecureString -String $coded -AsPlainText -Force)
}
