# The two small pieces of C# of the install (the server of the image and the writer of the image) are compiled by
# PowerShell, and a class that PowerShell compiled stays in its window, under its name, until the window is closed.
# The wizard is started again in the same window after U (Update) put a newer version into its folder: by its name
# alone, the class of the older version would be used again, with the newer script around it. On 19 December 2026
# the probe of task 14.4 was answered so by the server of the version before, which knew no probe. So a class is
# compiled under a name that carries the start of the SHA-256 of its source: a newer source gets a name of its own,
# and the same source is compiled once in a window.

# Compiles $Source, the C# of the class $Name, under the name of its version, unless that version is loaded already.
# Returns that name. $What names the piece in the message when it cannot be compiled.
function Initialize-ChapterTwoType {
    param([string]$Name, [string]$Source, [string]$What)
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try { $sum = $sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($Source)) } finally { $sha.Dispose() }
    $full = $Name + '_' + (-join @($sum[0..5] | ForEach-Object { $_.ToString('x2') }))
    if ($full -as [type]) { return $full }
    $code = [regex]::Replace($Source, '\b' + [regex]::Escape($Name) + '\b', $full)
    try { Add-Type -TypeDefinition $code -Language CSharp -ErrorAction Stop }
    catch { throw "$What could not be loaded on this server ($(("$($_.Exception.Message)" -split "`r?`n")[0]))" }
    return $full
}
