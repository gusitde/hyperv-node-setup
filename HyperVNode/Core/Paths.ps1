# The folder of Setup-HyperVNode.ps1, in one place.

# The answers file, the port names, the log and the report page live next to Setup-HyperVNode.ps1.
# The launcher hands its folder in; without it (the tests load the parts directly) it is the
# folder above the module folder.
$script:ScriptRoot = ''

function Get-ScriptFolder {
    if ($script:ScriptRoot) { return $script:ScriptRoot }
    if (-not $PSScriptRoot) { return '' }
    return (Split-Path -Parent (Split-Path -Parent $PSScriptRoot))
}

# The path of a file the wizard keeps next to Setup-HyperVNode.ps1 (the answers, the notes, the
# scan, the report page), or in the TEMP folder when the folder of the script is not known.
function Get-OutputPath {
    param([string]$Name)
    $dir = Get-ScriptFolder
    if (-not $dir) { $dir = [System.IO.Path]::GetTempPath() }
    return (Join-Path $dir $Name)
}

# The size of a file in bytes, or -1 when it is not there.
function Get-FileSize {
    param([string]$Path)
    if (-not $Path -or -not (Test-Path -LiteralPath $Path -PathType Leaf)) { return [int64]-1 }
    return [int64](Get-Item -LiteralPath $Path).Length
}
