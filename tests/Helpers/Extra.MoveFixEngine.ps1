# Helpers of the tests of the engine fixes of phase 5 (tests/Fix.Move*.Tests.ps1). They sit on top of the stand-in world of the moves
# (Extra.Move*.ps1) and add two things to it: a node whose Hyper-V cannot be reached and answers every Get-VM with an error of the
# category ObjectNotFound (no permission, its management service stopped), and owners of folders by name. ASCII only.

# The text that Hyper-V gives when it cannot reach a computer: its category is ObjectNotFound, as for a thing that is not there.
function global:Get-HVFixNoAccessText {
    param([string]$Fqdn)
    return ("Hyper-V encountered an error trying to access an object on computer '$Fqdn' because the object was not found. The object might " +
        'have been deleted, or you might not have permission to perform the task. Verify that the Virtual Machine Management service on the ' +
        'computer is running.')
}

# The nodes (full names, lower case) whose Hyper-V answers every Get-VM, with or without -Id, with that error. Call it in an It block or
# in BeforeEach, after Initialize-HVMoveTest: its mock comes after the world's and wins for those nodes.
function global:Set-HVFixNoAccess {
    param([string[]]$Fqdn)
    $global:HVFixNoAccess = @($Fqdn | ForEach-Object { "$_".ToLower() })
    Mock Get-VM {
        Add-HVCall 'Get-VM'
        Write-HVMoveNotFound -Text (Get-HVFixNoAccessText -Fqdn "$ComputerName") -Target "$ComputerName"
    } -ParameterFilter { @($global:HVFixNoAccess) -contains "$ComputerName".ToLower() }
}

# An owner as Get-ItemOwner gives it.
function global:New-HVFixOwner {
    param([string]$Name = 'BUILTIN\Administrators', [string]$Sid = 'S-1-5-32-544')
    return [pscustomobject]@{ Sid = $Sid; Name = $Name }
}

# Names the owner of a path (as the product asks for it: on a node the path of its administrative share).
function global:Set-HVFixOwner {
    param([string]$Path, $Owner)
    if ($null -eq $global:HVWorld.Owners) { $global:HVWorld.Owners = @{} }
    $global:HVWorld.Owners[$Path] = $Owner
}

# A user who may make folders on a data volume, and who is no administrator.
function global:Get-HVFixBob { return (New-HVFixOwner -Name 'CORP\bob' -Sid 'S-1-5-21-1-2-3-1105') }
