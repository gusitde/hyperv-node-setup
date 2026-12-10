# Stubs of the Windows storage cmdlets. They do not exist on macOS: each is a global function with the
# SAME parameter names as the real one, so that Pester can mock it. ASCII only.

function global:Get-Disk { [CmdletBinding()] param($Number) }
function global:Get-Partition { [CmdletBinding()] param($DriveLetter, $DiskNumber, $PartitionNumber) }
function global:Set-Partition { [CmdletBinding(SupportsShouldProcess)] param($DiskNumber, $PartitionNumber, $NewDriveLetter) }
function global:Get-Volume { [CmdletBinding()] param($DriveLetter, [Parameter(ValueFromPipeline = $true)]$Partition) process { } }
function global:Set-Disk { [CmdletBinding(SupportsShouldProcess)] param([int]$Number, [bool]$IsOffline, [bool]$IsReadOnly) }
function global:Initialize-Disk { [CmdletBinding(SupportsShouldProcess)] param([int]$Number, [string]$PartitionStyle) }
function global:New-Partition {
    [CmdletBinding(SupportsShouldProcess)]
    param([int]$DiskNumber, [switch]$UseMaximumSize, [string]$DriveLetter)
}
function global:Format-Volume {
    [CmdletBinding(SupportsShouldProcess)]
    param([string]$DriveLetter, $Partition, [string]$FileSystem, [int]$AllocationUnitSize, [string]$NewFileSystemLabel)
}
# The editions of an installation ISO (step 1.9) are read with the ISO mounted. Without these stubs a call would reach the
# real modules of the test computer, and the module Storage, loaded by it, would replace the stubs above for the rest of the file.
function global:Mount-DiskImage { [CmdletBinding()] param($ImagePath, $Access, [switch]$PassThru) }
function global:Dismount-DiskImage { [CmdletBinding()] param($ImagePath) }
function global:Get-WindowsImage { [CmdletBinding()] param($ImagePath, $Index) }
