# Two small programs of the test S-SWTALK-5, each started by it as a process of its own; no other helper loads this file.
#   ssh    stands in for the ssh of Windows as far as its console goes: it sets the console to raw as that one does once the
#          session is open, writes a prompt, notes the signs of the first line that it gets, answers each line, and at "exit"
#          puts back the modes that it found.
#   watch  runs in a hidden console window of its own, which it sets to UTF-8: it opens a conversation with the first one
#          through the wizard's own code, and notes the modes of its console before it, after the first prompt, after a
#          line, and at the end.
# Neither reaches a switch. Fictional names only. ASCII only.
param([string]$Act, [string]$Root, [string]$Folder)

$ErrorActionPreference = 'Stop'
$calls = '[DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)] ' +
    'public static extern IntPtr CreateFileW(string n, uint a, uint s, IntPtr x, uint d, uint f, IntPtr t);' +
    '[DllImport("kernel32.dll", SetLastError = true)] public static extern bool GetConsoleMode(IntPtr h, out uint m);' +
    '[DllImport("kernel32.dll", SetLastError = true)] public static extern bool SetConsoleMode(IntPtr h, uint m);'
$kernel = Add-Type -MemberDefinition $calls -Name Console -Namespace HVTest -PassThru
$both = [Convert]::ToUInt32('C0000000', 16)
$keys, $screen = 'CONIN$', 'CONOUT$' | ForEach-Object { $kernel::CreateFileW($_, $both, 3, [IntPtr]::Zero, 3, 0, [IntPtr]::Zero) }

# The modes of this console, its input and its screen.
function Get-ConsoleModes {
    $in = [uint32]0; $out = [uint32]0
    $null = $kernel::GetConsoleMode($keys, [ref]$in); $null = $kernel::GetConsoleMode($screen, [ref]$out)
    return @($in, $out)
}

if ($Act -eq 'ssh') {
    $was = Get-ConsoleModes
    $wire = [Console]::OpenStandardOutput(); $typed = [Console]::OpenStandardInput()
    $null = $kernel::SetConsoleMode($keys, 0x3e8); $null = $kernel::SetConsoleMode($screen, 0xf)
    $say = { param([string]$Text) $bytes = [Text.Encoding]::ASCII.GetBytes($Text); $wire.Write($bytes, 0, $bytes.Length); $wire.Flush() }
    & $say "`r`ntor-a# "
    $line = ''
    $first = Join-Path $Folder 'first.txt'
    while (($sign = $typed.ReadByte()) -ge 0) {
        if ($sign -ne 10) { $line += [char]$sign; continue }
        if (-not (Test-Path -LiteralPath $first)) { [System.IO.File]::WriteAllText($first, (@($line.ToCharArray() | ForEach-Object { [int]$_ }) -join ' ')) }
        if ($line -eq 'exit') { break }
        & $say "$line`r`nan answer`r`ntor-a# "
        $line = ''
    }
    # 3 is the mode in which PowerShell leaves the screen to a program that it starts: the ssh of Windows finds it and puts
    # it back. This stand-in is a PowerShell too and has changed that mode at its own start, so it cannot take it from $was.
    $null = $kernel::SetConsoleMode($keys, $was[0]); $null = $kernel::SetConsoleMode($screen, 3)
    exit 0
}

Get-ChildItem -LiteralPath (Join-Path $Root 'HyperVNode') -Recurse -Filter '*.ps1' | ForEach-Object { . $_.FullName }
$second = Join-Path $Root 'AzureLocalCluster'
foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $second 'Parts.psd1')).Parts)) { . (Join-Path $second $part) }
$script:ScriptRoot = $Folder
function Get-ChapterTwoSwitchClient { return (Join-Path $Folder 'raw.cmd') }
$notes = [ordered]@{}
try {
    [Console]::InputEncoding = [System.Text.Encoding]::UTF8
    $notes.before = Get-ConsoleModes
    $talk = Open-SwitchTalk -Address '10.10.50.251' -User 'admin'
    $notes.prompt = Get-ConsoleModes
    $notes.answer = (Read-SwitchAnswer -Talk $talk -Line 'show version').Lines -join '/'
    $notes.line = Get-ConsoleModes
    $notes.exit = Close-SwitchTalk -Talk $talk
    $notes.after = Get-ConsoleModes
}
catch { $notes.error = "$_" }
[System.IO.File]::WriteAllLines((Join-Path $Folder 'modes.txt'), [string[]]@($notes.Keys | ForEach-Object { "$_=$(@($notes[$_]) -join ' ')" }))
