# Mocks of paths and files. The paths on the drive V: (and every drive letter) are the world's, the
# paths of the real machine are handed on to the real command. ASCII only.

# Get-Acl exists only on Windows: a stand-in with its parameter names, so that a test can mock it (Start/Folder.ps1).
if (-not (Get-Command -Name Get-Acl -CommandType Cmdlet -ErrorAction SilentlyContinue)) {
    function global:Get-Acl { [CmdletBinding()] param([string]$LiteralPath, [string]$Path) }
}

# The owner and the findings of a file or folder (Start/Folder.ps1), from the world: key Owners (path -> @{ Sid; Name })
# and key Untrusted (path -> texts such as 'CORP\bob owns'). A path that the world does not name has no owner that is
# read and no finding, as on a server where only administrators write.
# The type of a drive (Start/Folder.ps1) comes from the world too: key DriveType ('Fixed' when the world does not name one,
# '' for a type that cannot be read), so the folder of the test counts as one on the server's own disk.
function global:Install-HVMocksTrust {
    Mock Get-ItemOwner { $o = $global:HVWorld.Owners; if ($o -and $o.ContainsKey("$Path")) { $o["$Path"] } }
    Mock Get-ItemTrustFindings { $u = $global:HVWorld.Untrusted; if ($u -and $u.ContainsKey("$Path")) { @($u["$Path"]) } }
    Mock Get-PathDriveType { if ($global:HVWorld.ContainsKey('DriveType')) { return "$($global:HVWorld.DriveType)" }; return 'Fixed' }
}

function global:Install-HVMocksPaths {
    Mock Get-OutputPath { & $global:RealJoinPath -Path (Get-HVFolder) -ChildPath $Name }
    Mock Get-AnswersPath { $global:HVAnswersPath }
    Mock Get-PhaseStatePath { $global:HVPhaseStatePath }
    Mock Get-PortMapPath { $global:HVMapPath }
    Mock Get-ReportTemplatePath { & $global:RealJoinPath -Path $global:HVRoot -ChildPath 'REPORT-TEMPLATE.html' }
    # macOS cannot join a path on the drive V: (no such PSDrive); Windows can
    Mock Join-Path { & $global:RealJoinPath -Path $Path -ChildPath $ChildPath }
    Mock Join-Path { "$Path\$ChildPath" } -ParameterFilter { "$Path" -match '^[A-Za-z]:\\' }
}

function global:Install-HVMocksTestPath {
    Mock Test-Path {
        $a = @{}
        if ($null -ne $LiteralPath) { $a.LiteralPath = $LiteralPath }
        if ($null -ne $Path) { $a.Path = $Path }
        if ($null -ne $PathType) { $a.PathType = $PathType }
        & $global:RealTestPath @a
    }
    Mock Test-Path { $global:HVWorld.VhdExists } -ParameterFilter { "$LiteralPath" -match '^[A-Za-z]:\\.*\.vhdx$' }
}

function global:Install-HVMocksItems {
    Mock Remove-Item { & $global:RealRemoveItem -LiteralPath $LiteralPath -Force:$Force }
    Mock Remove-Item {
        Add-HVCall 'Remove-Item'
        if (-not $global:HVWorld.VhdStuck) { $global:HVWorld.VhdExists = $false }
    } -ParameterFilter { "$LiteralPath" -match '^[A-Za-z]:\\' }
    Mock New-Item { & $global:RealNewItem -ItemType $ItemType -Path $Path }
    Mock New-Item { Add-HVCall 'New-Item' } -ParameterFilter { "$Path" -match '^[A-Za-z]:\\' }
    Mock Get-PSDrive { Add-HVCall 'Get-PSDrive'; if ($global:HVWorld.PSDrives.ContainsKey("$Name")) { $global:HVWorld.PSDrives["$Name"] } }
}

function global:Install-HVMocksRegistry {
    Mock Get-ChildItem {
        $a = @{}
        if ($null -ne $Path) { $a.Path = $Path }
        if ($null -ne $LiteralPath) { $a.LiteralPath = $LiteralPath }
        if ($null -ne $Filter) { $a.Filter = $Filter }
        if ($Force) { $a.Force = $true }
        & $global:RealGetChildItem @a
    }
    Mock Get-ChildItem {
        Add-HVCall 'Get-ChildItem'
        if ($global:HVWorld.RegChildren.ContainsKey("$LiteralPath")) { foreach ($x in @($global:HVWorld.RegChildren["$LiteralPath"])) { $x } }
    } -ParameterFilter { "$LiteralPath" -like 'HKLM:*' }
    Mock Get-ItemProperty { Add-HVCall 'Get-ItemProperty'; if ($global:HVWorld.Reg.ContainsKey("$LiteralPath")) { $global:HVWorld.Reg["$LiteralPath"] } }
}

function global:Install-HVMocksFiles {
    Install-HVMocksPaths
    Install-HVMocksTestPath
    Install-HVMocksItems
    Install-HVMocksRegistry
    Install-HVMocksTrust
    Mock Copy-IsoToDataVolume {
        Add-HVCall 'Copy-IsoToDataVolume'
        $global:HVWorld.IsoCopied = $true
        'V:\ISO\' + [System.IO.Path]::GetFileName($Source)
    }
    Mock Get-FileSize { if ($global:HVWorld.IsoCopied) { [int64]5GB } else { [int64]-1 } } -ParameterFilter { "$Path" -match '^[A-Za-z]:\\ISO\\' }
}
