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

# The CIM sessions that were made to one computer (New-CimSession), in their order. Each carries ComputerName,
# Authentication and OperationTimeoutSec as they were asked for, Asked (the classes read over it) and Removed.
function global:Get-HVCimSessions {
    param([string]$ComputerName)
    return @($global:HVWorld.CimSessions | Where-Object { $_.ComputerName -eq $ComputerName })
}

# The record file of the accounts that a run wrote.
function global:Get-HVRecord {
    $path = Join-Path (Get-HVFolder) 'HyperV-Node.delegation-record.json'
    if (-not (Test-Path -LiteralPath $path)) { return @() }
    return @(Get-Content -LiteralPath $path -Raw | ConvertFrom-Json)
}

# What phase 2 left behind for one node, for the tests of a node that must get nothing: Writes (the writes to its own
# account), Own (the names on its own account), Flag (its setting "any authentication protocol"), Names (its names on any
# account of the world), Recorded (its entries in the record file, and its names in any entry), Commands (the lines of the
# commands file that name it; 0 without a file).
function global:Get-HVNodeTrace {
    param([string]$Node)
    $short = $Node.ToUpper()
    # The node's short or full name as a whole name: after a slash or a quote, and before a quote, a dollar sign or the end.
    $named = "(?i)(/|')$([regex]::Escape($short))(\.corp\.example)?('|\`$|\z)"
    $names = @($global:HVWorld.AD.Values | ForEach-Object { @($_.Targets) } | Where-Object { "$_" -match $named })
    $record = @(Get-HVRecord)
    $recorded = @($record | Where-Object { $_.account -eq $short }).Count
    $recorded += @($record | ForEach-Object { @($_.added) } | Where-Object { "$_" -match $named }).Count
    $file = Join-Path (Get-HVFolder) 'HyperV-Node.delegation-commands.txt'
    $lines = @()
    if (Test-Path -LiteralPath $file) { $lines = @(Get-Content -LiteralPath $file | Where-Object { "$_" -match $named }) }
    return [pscustomobject]@{
        Writes = @($global:HVAdCalls | Where-Object { $_ -like "$short +*" }).Count; Own = @($global:HVWorld.AD[$short].Targets).Count
        Flag = (([int64]$global:HVWorld.AD[$short].Uac -band 0x1000000) -ne 0); Names = $names.Count; Recorded = $recorded; Commands = $lines.Count
    }
}

# The answer of the cluster taken as given, for the tests of a gate that comes after it: the cluster is not looked up in
# Active Directory and not asked itself (Confirm-ClusterAnswer confirms the first answer as it is), and the computer that
# answers for a node is taken to carry the name the cluster gave it (Test-NodeOwnComputer). Call it after the mocks.
function global:Install-HVClusterAsGiven {
    Mock Confirm-ClusterAnswer { Add-HVCall 'Confirm-ClusterAnswer'; '' }
    Mock Test-NodeOwnComputer { $true }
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
