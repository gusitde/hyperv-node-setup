# Extra helpers of the cluster link tests (phase 2): a run of the phase, the real functions that the common
# mocks replace, and the extra mocks (Install-HVMocksExtraCluster, called in BeforeEach after Install-HVMocks).
# World additions: $global:HVAdIgnore (a write that Active Directory accepts but does not keep), $global:HVStaleDc
# (the second domain controller has no targets yet), $global:HVAdRefusal (the text Active Directory refuses with),
# $global:HVDelegationBlock (why the signed-in account can never be delegated). Fictional names only. ASCII only.

# One phase 2 run on the stand-in server: the cluster AZL-OLD is given (fixed), the answers are queued.
function global:Invoke-HVLinkRun {
    param([string[]]$Answers = @(), [hashtable]$Extra = @{})
    Clear-HVRun
    if ($Answers.Count -gt 0) { Set-HVAnswers $Answers }
    $values = @{ ClusterName = 'AZL-OLD' } + $Extra
    return (Get-HVExit (Invoke-PhaseLink -Cfg (New-HVCfg -Extra $values)))
}

# A settings object as the questions run makes it (Resolve.ps1): the source, and the list of settings read from saved answers.
function global:New-HVCfgAsked {
    param([hashtable]$Extra = @{}, [string]$Source = 'questions', [string[]]$FromSaved = @())
    $cfg = New-HVCfg -Extra $Extra
    $cfg.Source = $Source
    $cfg | Add-Member -NotePropertyName FromSaved -NotePropertyValue @($FromSaved) -Force
    return $cfg
}

# The real function of the product under the name <Name>Real (the common mocks replace the original).
function global:Import-HVRealFunction {
    param([string]$Name)
    $match = [regex]::Match((Get-HVSourceText), "(?s)function $Name \{.*?\r?\n\}\r?\n")
    if (-not $match.Success) { throw "function $Name not found in the code" }
    Invoke-Expression $match.Value.Replace("function $Name", "function global:${Name}Real")
}

# The error that a cluster read throws: its message and its error id (which carries the error number).
function global:New-HVCimError {
    param([string]$Message, [string]$ErrorId)
    $exception = New-Object System.InvalidOperationException $Message
    return (New-Object System.Management.Automation.ErrorRecord $exception, $ErrorId, 'NotSpecified', $null)
}

# The record file of the accounts that a run wrote.
function global:Get-HVRecord {
    $path = Join-Path (Get-HVFolder) 'HyperV-Node.delegation-record.json'
    if (-not (Test-Path -LiteralPath $path)) { return @() }
    return @(Get-Content -LiteralPath $path -Raw | ConvertFrom-Json)
}

# The mocks that the link tests add to Install-HVMocks.
function global:Install-HVMocksExtraCluster {
    $global:HVAdRefusal = ''
    $global:HVDelegationBlock = ''
    $global:HVAdIgnore = $false
    $global:HVStaleDc = $false
    Mock Get-AccountDelegationBlock { "$global:HVDelegationBlock" }
    Mock Find-Cluster {
        Add-HVCall 'Find-Cluster'
        $result = $global:HVWorld.ClusterResult
        if ($result -and $Name -in @('AZL-OLD', 'azl-old', 'AZL-N1', 'azl-n1')) { return $result }
        return @{ Error = "'$Name' was not found in DNS or Active Directory."; Name = ''; Fqdn = ''; Domain = ''; Nodes = @() }
    }
    Mock Get-DirectoryComputer {
        Add-HVCall 'Get-DirectoryComputer'
        $short = Get-HVShortName -Name $Name
        if (-not $global:HVWorld.AD.ContainsKey($short)) { return (New-HVAdMissing -Short $short) }
        $account = $global:HVWorld.AD[$short]
        if ($global:HVStaleDc -and $Server -eq 'dc02.corp.example') { $account = $account.Clone(); $account.Targets = @() }
        return $account
    }
    Mock Add-DirectoryDelegation {
        Add-HVCall 'Add-DirectoryDelegation'
        if ($global:HVAdIgnore) { return }
        if ($global:HVAdRefusal -and ($global:HVWorld.AdFail -eq '*' -or $global:HVWorld.AdFail -ieq $Name)) { throw $global:HVAdRefusal }
        Set-HVDelegation -Name $Name -Spns $Spns -Flag $Flag
    }
}
