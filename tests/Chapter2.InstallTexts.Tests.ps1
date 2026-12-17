# Entry 27 of chapter 2: the texts that the wizard writes into the install image of a server (S-INS-10): the answer
# file of Windows Setup, the script that takes the boot mirror before Setup, the script of the first start, and the
# script that runs after Setup. Nothing is built and no server is reached. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
}
AfterAll { Restore-HVEnvironment }

Describe 'Entry 27: the texts of the install image' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
    }

    # Given the texts that the wizard writes into the image; When they are read; Then the answer file names no
    # disk and holds the password only in the form that Setup reads, the script before Setup takes the one disk of
    # the boot card and parks on none or two, the first-start script is PowerShell without an error, and the
    # script after Setup still runs Microsoft's own first start; So that the install lands on the boot mirror and
    # on nothing else; As measured by the texts themselves.
    It 'S-INS-10: the texts of the image: no disk is named in the answer file, and only the one disk of the boot card is taken' {
        $secret = ConvertTo-SecureString -String 'Pass-word-of-the-test-1' -AsPlainText -Force
        $answer = Get-InstallAnswerText -Plan @{ Name = 'AZN-01'; TimeZone = 'W. Europe Standard Time' } -Password $secret
        { [xml]$answer } | Should -Not -Throw
        $answer | Should -Not -Match 'DiskConfiguration|DiskID|Pass-word-of-the-test-1'
        $answer | Should -Match '<InstallToAvailablePartition>true</InstallToAvailablePartition>'
        $answer | Should -Match 'azl\\pick\.cmd'
        $pick = Get-InstallPickText
        $pick | Should -Match 'DELLBOSS'
        $pick | Should -Match 'REFUSING'
        @($pick -split "`r?`n" | Where-Object { $_ -match '^\s*clean\s*$|echo clean' }).Count | Should -Be 1
        $plan = @{ Address = '10.10.50.11'; Prefix = 24; Gateway = '10.10.50.1'; Dns = @('10.10.50.2'); Mac = '02:00:00:00:01:A3' }
        $plan.Alive = 'http://10.10.50.5:47311/w/alive'
        $first = Get-InstallFirstText -Plan $plan
        $errors = $null
        $null = [System.Management.Automation.Language.Parser]::ParseInput($first, [ref]$null, [ref]$errors)
        @($errors).Count | Should -Be 0
        $first | Should -Match '5986'
        (Get-InstallCompleteText) | Should -Match 'Bootstrap-Setup\.ps1 -Install'
    }
}
