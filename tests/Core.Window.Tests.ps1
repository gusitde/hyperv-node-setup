# Core/Window.ps1: texts and tables in a window that is narrower than they are. The width of the window is mocked; the
# width of a real one is read by Get-ConsoleWidth, which gives 0 where no window shows the text (as in most test runs).
# Fictional names only. ASCII only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'A text in a narrow window' {
    BeforeEach {
        $script:Shown = [System.Collections.Generic.List[string]]::new()
        $script:Logged = [System.Collections.Generic.List[string]]::new()
        Mock Write-Host { foreach ($line in ("$Object" -split "`n")) { $script:Shown.Add($line.TrimEnd("`r")) } }
        Mock Write-DetailLog { $script:Logged.Add($Text) }
        Mock Get-ConsoleWidth { 60 }
    }

    # S-WRAP-1 A line is broken between its words.
    #   Given   a window that takes 60 characters in a line, and a WARN line of 150 characters,
    #   When    the wizard writes it,
    #   Then    no line of the window is longer than 60, no word is cut, and the lines after the first one start under its text,
    #   So that a person reads whole words at the console of a server, whose window is seldom wider than 105 characters,
    #   As measured by the lines written to the window; the detail log has the text as one line.
    It 'S-WRAP-1: a long line is broken between its words, under the text of the first line, and the log keeps it whole' {
        $text = 'The drive of the second node is formatted with 512 bytes, and the new cluster wants 4096 bytes: its virtual disks are copied and not moved'
        Write-Line 'WARN' $text
        $script:Shown.Count | Should -BeGreaterThan 2
        @($script:Shown | Where-Object { $_.Length -gt 60 }).Count | Should -Be 0
        $script:Shown[0] | Should -Match '^  WARN  The drive '
        @($script:Shown | Select-Object -Skip 1 | Where-Object { $_ -notmatch '^ {8}\S' }).Count | Should -Be 0
        (@($script:Shown | ForEach-Object { $_.Trim() }) -join ' ') | Should -Be "WARN  $text"
        $script:Logged[0] | Should -Be "WARN  $text"
    }
    It 'the explanation of a task keeps its label in front: the lines after the first start under its text' {
        Write-StepText -Label 'What:' -Lines 'copies the disk files of the VM to this server and compares every one of them.', 'second'
        $script:Shown[0] | Should -Match '^      What: copies '
        $script:Shown[1] | Should -Match '^ {12}\S'
        $script:Shown[-1] | Should -Be '            second'
        @($script:Shown | Where-Object { $_.Length -gt 60 }).Count | Should -Be 0
    }

    # S-WRAP-4 The explanation of a task is broken once.
    #   Given   a window that takes 98 characters in a line, and a task whose explanation the code keeps in lines that are longer, and a list,
    #   When    the explanation is written,
    #   Then    its sentences are broken where the window ends and not where the code broke them too, and an item of the list keeps its line,
    #   So that a person reads sentences, and no word stands alone on a line,
    #   As measured by the lines written to the window; the detail log has the lines of the code.
    It 'S-WRAP-4: the explanation of a task is broken where the window ends, and not where the code broke it too' {
        Mock Get-ConsoleWidth { 98 }
        $what = @('asks which server of the parameters file is installed. A node of the new cluster, and a node',
            'of an old cluster that neither step 11 paused nor step 17 released, end the step here. Then it',
            'takes the address of its iDRAC from that file.', '- the first item of a list', '- the second one')
        Write-StepText -Label 'What:' -Lines $what
        $script:Shown.Count | Should -Be 5
        @($script:Shown | Where-Object { $_.Length -gt 98 }).Count | Should -Be 0
        @($script:Shown | Select-Object -First 2 | Where-Object { $_.Length -lt 85 }).Count | Should -Be 0
        @($script:Shown | Select-Object -Last 2) | Should -Be @('            - the first item of a list', '            - the second one')
        $script:Logged[0] | Should -Be "What: $($what -join "`n")"
    }
    # The same rule for a line that goes on with a name or a number; an item of a list and the path of a file stay alone.
    It 'S-WRAP-4: a line that goes on with a name belongs to its sentence, and an item or a path does not' {
        $full = 'The entry of a VM goes into the record of this step before anything is changed for it, and into'
        $rows = @(
            @{ Before = $full; Line = 'HyperV-Node.cluster-moves.json next to the script.'; On = $true }
            @{ Before = $full; Line = '13.3 as well'; On = $true }
            @{ Before = 'CHANGES AZURE'; Line = 'NO WAY BACK'; On = $false }
            @{ Before = "$full."; Line = 'Then the next one.'; On = $false }
            @{ Before = "$full"; Line = 'C:\ClusterStorage\UserStorage_1\APP-VM-01\disk.vhdx (20 GB)'; On = $false }
            @{ Before = "C:\ClusterStorage\UserStorage_1\$('x' * 60)\disk.vhdx (20 GB)"; Line = 'Then the folders that are empty.'; On = $false }
            @{ Before = "- $full"; Line = 'Then the next one'; On = $false }
            @{ Before = 'short'; Line = 'and it goes on'; On = $true }
            @{ Before = ''; Line = 'the first line'; On = $false }
        )
        foreach ($row in $rows) { Test-SentenceGoesOn -Before $row.Before -Line $row.Line | Should -Be $row.On -Because "$($row.Before) / $($row.Line)" }
    }
    It 'a question, its reason and an entry of a list are broken the same way' {
        Mock Read-Answer { '1' }
        Mock Clear-PendingInput { }
        $entry = 'Move VMs from the cluster to this server, one after the other, with a check before and after each'
        $null = Read-Choice -Question 'Which of the two ways do the VMs go this time, to this server or back?' -Options $entry -Foot "Marks: $('x ' * 40)"
        @($script:Shown | Where-Object { $_.Length -gt 60 }).Count | Should -Be 0
        ($script:Shown -join '|') | Should -Match '     1\) Move VMs .*\| {8}\S'
    }
    It 'an explanation that the code keeps on several lines is one sentence again before it is broken' {
        Write-Explain 'Every step then shows as not run yet, and step 1 asks its questions again, with the',
            'values of today in brackets. The logs', 'of the runs stay.', 'Nothing else is deleted.', '    show vlan 713'
        $script:Shown[-2] | Should -Be '  Nothing else is deleted.'
        $script:Shown[-1] | Should -Be '      show vlan 713'
        @($script:Shown | Where-Object { $_.Length -gt 60 }).Count | Should -Be 0
        @($script:Shown | Select-Object -SkipLast 3 | Where-Object { $_.Length -lt 45 }).Count | Should -Be 0
    }
    It 'an explanation that fits the window keeps the lines it has in the code' {
        Write-Explain 'The first line is short, and', 'the second one goes on.'
        $script:Shown | Should -Be @('  The first line is short, and', '  the second one goes on.')
    }
    It 'a word that is longer than the window stays whole, and the text after it goes on in a line of its own' {
        $path = 'C:\ClusterStorage\UserStorage_1\' + ('folder-' * 8) + 'os.vhdx'
        Format-ScreenText -Text "  OK    $path was copied" -Indent 8 | Should -Be "  OK    $path`n        was copied"
    }
    It 'a command is one line: it can be copied from the window as it stands' {
        $step = New-FlowStep -Id '1.1' -Name 'N' -Command ('Get-VM -Name AZL-VM01 | Move-VM ' + ('-Switch Value ' * 9)).Trim()
        Write-StepHead -Step $step -Number 1 -Total 1
        @($script:Shown | Where-Object { $_ -match '^      Command: ' })[0].Length | Should -BeGreaterThan 100
    }

    # S-WRAP-2 Nothing is broken when no window shows the text.
    #   Given   output that goes into a file or to another program (its width counts as 0),
    #   When    the wizard writes a long line and a wide table,
    #   Then    both are written as they are, on one line each and at full width,
    #   So that a log, a transcript or a script that reads the text finds it whole,
    #   As measured by the lines written.
    It 'S-WRAP-2: with no window a long line and a wide table are written as they are' {
        Mock Get-ConsoleWidth { 0 }
        Write-Line 'OK' ('word ' * 60).Trim()
        $script:Shown.Count | Should -Be 1
        $script:Shown.Clear()
        Write-Table @([pscustomobject]@{ Name = 'a' * 50; Note = 'b' * 90 })
        @($script:Shown | Where-Object { $_ -match '^a{50} b{90}\s*$' }).Count | Should -Be 1
    }
}

Describe 'A table in a narrow window' {
    BeforeEach {
        $script:Shown = ''
        $script:Logged = ''
        Mock Write-Host { $script:Shown = "$Object" }
        Mock Write-DetailLog { $script:Logged = $Text }
        Mock Get-ConsoleWidth { 100 }
        $script:Rows = @(
            [pscustomobject][ordered]@{ Name = 'APP-WEB01'; vCPU = 2; Memory = 4.5
                Note = 'its second disk lies on another volume than the first one, and both move'
                Path = 'the folder of the VM on the volume that has the most room of all'; Cards = @('LAN', 'Storage') }
            [pscustomobject][ordered]@{ Name = 'APP-DB02'; vCPU = 16; Memory = 64; Note = ''; Path = 'short'; Cards = @() })
    }

    # S-WRAP-3 A table keeps its columns.
    #   Given   a window that takes 100 characters in a line, and a table whose rows are 170 characters long,
    #   When    the wizard writes it,
    #   Then    no line is longer than 100, every column is there with its name, and a long cell goes on under itself,
    #   So that a row can be read as a row,
    #   As measured by the lines written to the window; the detail log has the table at its full width.
    It 'S-WRAP-3: a table that is wider than the window gets narrower columns, and none is lost' {
        Write-Table $script:Rows
        $lines = @($script:Shown -split "`r?`n" | ForEach-Object { $_.TrimEnd() } | Where-Object { $_ })
        @($lines | Where-Object { $_.Length -gt 100 }).Count | Should -Be 0
        foreach ($name in 'Name', 'vCPU', 'Memory', 'Note', 'Path', 'Cards') { $lines[0] | Should -Match "\b$name\b" }
        $script:Shown | Should -Match 'APP-DB02'
        (($script:Shown -replace '\s+', ' ') -split ' ') | Should -Contain 'volume'
        @($script:Logged -split "`r?`n" | Where-Object { $_.TrimEnd().Length -gt 150 }).Count | Should -BeGreaterThan 0
    }
    It 'a table that fits the window is the same in the window and in the log' {
        Write-Table @([pscustomobject]@{ Name = 'APP-WEB01'; Note = 'fits' })
        $script:Shown.TrimStart("`r", "`n") | Should -Be $script:Logged
    }
    It 'a window too narrow for all columns shows the table as it is: a column of 12 characters is the narrowest' {
        Mock Get-ConsoleWidth { 60 }
        $row = [ordered]@{}
        foreach ($n in 1..8) { $row["Column$n"] = 'x' * 30 }
        @(Get-TableColumns -Rows @([pscustomobject]$row)).Count | Should -Be 0
    }
    It 'the widest columns give way first, and the narrow ones keep their width' {
        $columns = @(Get-TableColumns -Rows $script:Rows)
        @($columns | Where-Object { $_.Name -eq 'Name' })[0].Width | Should -Be 9
        @($columns | Where-Object { $_.Name -eq 'Cards' })[0].Width | Should -Be '{LAN, Storage}'.Length
        $note = @($columns | Where-Object { $_.Name -eq 'Note' })[0].Width
        $note | Should -Be @($columns | Where-Object { $_.Name -eq 'Path' })[0].Width
        ($columns | ForEach-Object { $_.Width } | Measure-Object -Sum).Sum + 5 | Should -BeLessOrEqual 100
    }
    It 'a window wider than 220 characters: the table is never made wider than 220' {
        Mock Get-ConsoleWidth { 400 }
        $columns = @(Get-TableColumns -Rows @([pscustomobject]@{ A = 'a' * 200; B = 'b' * 180 }))
        ($columns | ForEach-Object { $_.Width } | Measure-Object -Sum).Sum + 1 | Should -BeLessOrEqual 220
    }
}

Describe 'The width of the window' {
    It 'is 0 when the output goes into a file or to another program, and else one less than the window' {
        $expected = 0
        if (-not [Console]::IsOutputRedirected) {
            $width = [int]$Host.UI.RawUI.WindowSize.Width
            if ($width -ge 60) { $expected = $width - 1 }
        }
        Get-ConsoleWidth | Should -Be $expected
    }
}
