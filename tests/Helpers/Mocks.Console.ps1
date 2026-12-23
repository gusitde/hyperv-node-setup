# Mocks of asking and printing: the typed answers, the keys, the console text. ASCII only.

# The next answer to a question: the queue first, then the default answer. It does what the real Read-Answer
# does with the counters of empty and of typed answers (Core/Console.ps1), so that nobody is there after 40
# empty ones and the first page knows whether anything was typed.
function global:Get-HVNextAnswer {
    param([string]$Prompt)
    [void]$global:HVConsole.Add(('  ASK   {0}' -f $Prompt))
    [void]$global:HVPrompts.Add($Prompt)
    if ($global:HVPrompts.Count -gt 600) { throw 'test guard: the product asked more than 600 questions (a loop?)' }
    $answer = [string]$global:HVDefaultAnswer
    if ($global:HVAnswers.Count -gt 0) { $answer = [string]$global:HVAnswers.Dequeue() }
    if ($answer.Trim()) { Set-HVEmptyAnswers 0; & $global:HVTypedAdd } else { Set-HVEmptyAnswers ((Get-HVEmptyAnswers) + 1) }
    return $answer
}

function global:Install-HVMocksAsking {
    Mock Test-IsAdmin { $true }
    Mock Test-CanAsk { $global:HVCanAsk -and ((Get-HVEmptyAnswers) -lt 40) }
    Mock Test-DesktopDialog { $global:HVDesktop }
    Mock Test-CanReadKey { $global:HVCanReadKey }
    Mock Test-RemoteSession { $global:HVRemote }
    Mock Read-Key { Add-HVCall 'Read-Key'; $global:HVKeys.Dequeue() }
    Mock Show-IsoDialog { Add-HVCall 'Show-IsoDialog'; '' }
    Mock Read-Answer { Add-HVCall 'Read-Answer'; Get-HVNextAnswer -Prompt $Prompt }
}

# The width of the window counts as not known: a text is then never broken, also when the tests run in a window.
function global:Install-HVMocksPrinting {
    Mock Get-ConsoleWidth { 0 }
    Mock Write-Line { [void]$global:HVLines.Add("$Status $Text"); [void]$global:HVConsole.Add(('  {0,-5} {1}' -f $Status, $Text)) }
    Mock Write-Section { [void]$global:HVConsole.Add(''); [void]$global:HVConsole.Add(('==== {0} ' -f $Title).PadRight(78, '=')) }
    Mock Write-Table {
        if (@($Rows).Count -gt 0) { [void]$global:HVConsole.Add((($Rows | Format-Table -Property * -AutoSize -Wrap | Out-String -Width 220).TrimEnd())) }
    }
    Mock Write-Host { if ($null -ne $Object) { [void]$global:HVConsole.Add("$Object") } }
}

function global:Install-HVMocksConsole {
    Install-HVMocksAsking
    Install-HVMocksPrinting
    Mock Start-Sleep { Add-HVCall "Start-Sleep:$Seconds" }
}
