# Helpers of the security tests (version 2.0.1): hostile values built from character numbers, the PowerShell parser as the
# eye that never runs a text, the real printing functions, a copy of the module folder. ASCII only: a special character
# is built from its number, never typed. Nothing here runs a hostile text.

$global:HVSecProject = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '../..')).Path

# A text from character numbers and plain parts: Join-SecText 'AZL' 0x0A 'x' gives AZL, a line feed, x.
function global:Join-SecText {
    $out = ''
    foreach ($part in $args) { if ($part -is [int]) { $out += [string][char]$part } else { $out += "$part" } }
    return $out
}

# The names of the commands that a text holds, found by the parser (the text is never run).
function global:Get-SecCommandNames {
    param([string]$Text)
    $tokens = $null; $errors = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseInput($Text, [ref]$tokens, [ref]$errors)
    $found = $ast.FindAll({ param($a) $a -is [System.Management.Automation.Language.CommandAst] }, $true)
    return @($found | ForEach-Object { "$($_.GetCommandName())".ToUpperInvariant() })
}

# The parse errors of a text.
function global:Get-SecParseErrors {
    param([string]$Text)
    $tokens = $null; $errors = $null
    $null = [System.Management.Automation.Language.Parser]::ParseInput($Text, [ref]$tokens, [ref]$errors)
    return @($errors)
}

# True when a text is exactly one string constant that reads back as $Expected.
function global:Test-SecOneConstant {
    param([string]$Text, [string]$Expected)
    $tokens = $null; $errors = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseInput($Text, [ref]$tokens, [ref]$errors)
    if ($errors.Count -gt 0) { return $false }
    $all = @($ast.FindAll({ param($a) $true }, $true) | Where-Object { $_ -isnot [System.Management.Automation.Language.ScriptBlockAst] -and
        $_ -isnot [System.Management.Automation.Language.NamedBlockAst] -and $_ -isnot [System.Management.Automation.Language.PipelineAst] -and
        $_ -isnot [System.Management.Automation.Language.CommandExpressionAst] })
    if ($all.Count -ne 1 -or $all[0] -isnot [System.Management.Automation.Language.StringConstantExpressionAst]) { return $false }
    return ($all[0].Value -ceq $Expected)
}

# The real printing functions of the product in place of the mocks that only record text: what they print is what the
# console would show, and Write-Host (mocked) puts it into $global:HVConsole. Call it in BeforeEach after Install-HVMocks.
function global:Install-HVMocksRealPrinting {
    foreach ($name in 'Write-Line', 'Write-Section', 'Write-Table') { Import-HVRealFunction -Name $name }
    Mock Write-Line { [void]$global:HVLines.Add("$Status $Text"); Write-LineReal -Status $Status -Text $Text }
    Mock Write-Section { Write-SectionReal -Title $Title }
    Mock Write-Table { Write-TableReal -Rows $Rows }
}

# The real Find-Cluster (it asks the stand-in CIM of the world) in place of the mock of the link tests.
function global:Install-HVMocksRealFindCluster {
    Import-HVRealFunction -Name 'Find-Cluster'
    Mock Find-Cluster { Add-HVCall 'Find-Cluster'; Find-ClusterReal -Name $Name }
}

# The console entries that carry a control character that a table may not keep (all but tab, CR and LF): 0x00-0x08, 0x0B, 0x0C,
# 0x0E-0x1F and 0x7F-0x9F. A table entry is many lines, so the breaks stay; a line of text has none (checked by Get-SecBreakLines).
function global:Get-SecControlLines {
    return @($global:HVConsole | Where-Object { "$_" -match '[\x00-\x08\x0B\x0C\x0E-\x1F\x7F-\x9F]' })
}

# The console entries that hold a CR (a table is cut at line feeds only, a CR would move the cursor to the start of the line).
function global:Get-SecBreakLines {
    return @($global:HVConsole | Where-Object { "$_" -match "`r" })
}

# More nodes in the cluster of the world: AZL-N4 and up to AZL-N<Count> (answer of the cluster, accounts, the nodes themselves).
function global:Add-SecNodes {
    param($W, [int]$Count)
    for ($i = 4; $i -le $Count; $i++) {
        $n = "AZL-N$i"; $f = "azl-n$i.corp.example"
        $W.Cluster.Nodes += @{ Name = $n; State = 0 }
        $W.ClusterResult.Nodes += [pscustomobject]@{ Name = $n; Fqdn = $f; State = 'Up' }
        $W.AD[$n] = New-HVAdAccount -Name $n -Dns $f
        $W.Nodes[$f] = New-HVClusterNode
    }
}

# Copies a folder with all it holds (.NET calls: Copy-Item -Recurse takes seconds for a hundred files).
function global:Copy-SecFolder {
    param([string]$From, [string]$To)
    foreach ($file in [System.IO.Directory]::GetFiles($From, '*', 'AllDirectories')) {
        $target = Join-Path $To $file.Substring($From.Length + 1)
        $null = [System.IO.Directory]::CreateDirectory((Split-Path -Parent $target))
        [System.IO.File]::Copy($file, $target)
    }
}

# A copy of the module folder in a new temp folder: returns the path of the copy of HyperVNode (never the project itself).
function global:New-SecModuleCopy {
    $root = Join-Path ([System.IO.Path]::GetTempPath()) ('hvsec-' + [guid]::NewGuid().ToString('N'))
    $null = [System.IO.Directory]::CreateDirectory($root)
    Copy-SecFolder -From (Join-Path $global:HVSecProject 'HyperVNode') -To (Join-Path $root 'HyperVNode')
    return (Join-Path $root 'HyperVNode')
}

# Removes a copy made by New-SecModuleCopy (its parent folder).
function global:Remove-SecModuleCopy {
    param([string]$Copy)
    if ($Copy) { Remove-Item -LiteralPath (Split-Path -Parent $Copy) -Recurse -Force -ErrorAction SilentlyContinue }
}

# Imports the module of a copy; returns @{ Ok; Message; Exports }. The module is removed again.
function global:Import-SecModule {
    param([string]$Copy)
    $result = @{ Ok = $true; Message = ''; Exports = @() }
    try { Import-Module -Name (Join-Path $Copy 'HyperVNode.psd1') -Force -DisableNameChecking -ErrorAction Stop }
    catch { $result.Ok = $false; $result.Message = "$($_.Exception.Message)" }
    $module = Get-Module -Name HyperVNode
    if ($module) { $result.Exports = @($module.ExportedCommands.Keys); Remove-Module -Name HyperVNode -Force }
    return $result
}

# The names that Windows gives the account numbers of the stand-in permission lists (others cannot be named).
$global:SecNames = @{ 'S-1-5-21-1-2-3-1105' = 'CORP\bob'; 'S-1-5-32-545' = 'BUILTIN\Users'; 'S-1-1-0' = 'Everyone'
    'S-1-5-32-544' = 'BUILTIN\Administrators'; 'S-1-5-18' = 'NT AUTHORITY\SYSTEM' }

# An account number as a permission list hands it over: Value, and Translate, which names it (or throws, as Windows does
# for a number it cannot name).
function global:New-SecSid {
    param([string]$Value)
    $sid = [pscustomobject]@{ Value = $Value }
    $sid | Add-Member -MemberType ScriptMethod -Name Translate -Value {
        param($Type)
        if (-not $global:SecNames.ContainsKey($this.Value)) { throw 'Some or all identity references could not be translated.' }
        return [pscustomobject]@{ Value = $global:SecNames[$this.Value] }
    }
    return $sid
}

# One entry of a permission list: the account, the rights (a number) and Allow or Deny.
function global:New-SecAce {
    param([string]$Sid, [int]$Rights, [string]$Type = 'Allow')
    return [pscustomobject]@{ IdentityReference = (New-SecSid -Value $Sid); FileSystemRights = $Rights; AccessControlType = $Type }
}

# What Get-Acl returns, as far as the wizard reads it: GetOwner (the owner, or nothing) and GetAccessRules (the entries).
function global:New-SecAcl {
    param([string]$Owner = '', [object[]]$Rules = @())
    $acl = [pscustomobject]@{ Owner = $null; Rules = @($Rules) }
    if ($Owner) { $acl.Owner = New-SecSid -Value $Owner }
    $acl | Add-Member -MemberType ScriptMethod -Name GetOwner -Value { param($Type) return $this.Owner }
    $acl | Add-Member -MemberType ScriptMethod -Name GetAccessRules -Value { param($Explicit, $Inherited, $Type) return $this.Rules }
    return $acl
}

# A stand-in directory entry for Add-DirectoryDelegation: Properties['x'] is a list with a Value, CommitChanges is counted.
function global:Initialize-SecDirectoryTypes {
    if ('SecDirEntry' -as [type]) { return }
    Add-Type -TypeDefinition @'
public class SecDirProp : System.Collections.ArrayList { public object Value; }
public class SecDirProps {
    public System.Collections.Generic.Dictionary<string, SecDirProp> Items = new System.Collections.Generic.Dictionary<string, SecDirProp>();
    public SecDirProp this[string key] { get { if (!Items.ContainsKey(key)) { Items[key] = new SecDirProp(); } return Items[key]; } }
}
public class SecDirEntry { public SecDirProps Properties = new SecDirProps(); public int Commits; public void CommitChanges() { Commits++; } }
'@
}

# The searcher that New-DirectoryComputerSearcher is mocked to return: FindOne answers $Found (counted in $global:SecSearched).
function global:New-SecSearcher {
    param($Found)
    $searcher = [pscustomobject]@{ Found = $Found }
    $searcher | Add-Member -MemberType ScriptMethod -Name FindOne -Value { return $this.Found }
    return $searcher
}

# What FindOne returns for an account: Properties as the directory answers them, and an entry to write to.
function global:New-SecFound {
    param([string]$Dns = 'azl-n1.corp.example', $Entry = $null)
    $props = @{ dnshostname = @($Dns); distinguishedname = @('CN=AZL-N1,OU=Servers,DC=corp,DC=example'); useraccountcontrol = @(4096)
        'msds-allowedtodelegateto' = @() }
    $found = [pscustomobject]@{ Properties = $props; Entry = $Entry }
    $found | Add-Member -MemberType ScriptMethod -Name GetDirectoryEntry -Value { return $this.Entry }
    return $found
}
