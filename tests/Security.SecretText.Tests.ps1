# Secrets and the log of Windows. A server can be told, by a policy of its domain, to write down what every command and function of
# PowerShell is given (module logging); the log can be read by more people than the administrators, and is often sent on to a
# collection. The wizard says of each password that it is not logged: so no command and no function is given one as text. What a method
# is given does not stand in that log, and of a protected text or of a table only its kind does. Measured on 24 December 2026 in Windows
# PowerShell 5.1 with the log switched on for every module: before, four secrets stood in it; now none. ASCII only.
#
# S-SECLOG-1  Given a server that writes down what the commands of PowerShell are given
#             When  the wizard works with a password, a key or a sign-in
#             Then  no command and no function of it is given one as text, but Microsoft's own command on the new server
#             So that nobody reads a password in an event log, or where such logs are collected
#             As measured by the syntax trees of every file of the wizard
# S-SECLOG-2  Given a line that gives a secret as text, in one of the ways that PowerShell has
#             When  the code is read
#             Then  the line is named, and a line that gives it protected, in a table or to a method is not
#             So that a later change cannot bring the fault back unseen
#             As measured by one made-up line for each way
# S-SECLOG-3  Given the four secrets that were given as text before
#             When  they are handed on the new way
#             Then  each arrives whole: at the directory, in the vault (two), and at Microsoft's command on the new server
#             So that the repair costs no function
#             As measured by the text that arrives, compared with the one that was typed

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Folders = @('HyperVNode', 'AzureLocalCluster') | ForEach-Object { Join-Path $global:HVRoot $_ }
    $two = $script:Folders[1]
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $two 'Parts.psd1')).Parts)) { . (Join-Path $two $part) }
    function Get-HVPlainText { param($Secret) [System.Net.NetworkCredential]::new('', $Secret).Password }
}
AfterAll { Restore-HVEnvironment }

Describe 'A secret is never given as text' {
    BeforeEach { Reset-HV; Install-HVMocks }

    It 'S-SECLOG-1: no command and no function of the wizard is given a password, a key or a sign-in as text' {
        $texts = Get-HVSecretTexts -Folders $script:Folders
        $texts.Count | Should -BeGreaterThan 400 -Because 'every file of the two modules is read'
        $places = @(Get-HVSecretFunctions -Texts $texts)
        foreach ($name in 'ConvertFrom-GuestSecret', 'Get-GuestSecretValue', 'Get-GuestAnswerXml', 'Get-InstallAnswerText') {
            $places | Should -Contain $name -Because 'it returns the text of a secret, and the reading finds that by itself'
        }
        $only = 'ArcStep.ps1: Invoke-AzStackHciArcInitialization'
        @(Get-HVSecretFaults -Texts $texts) | Should -Be @($only) -Because 'it runs on the new server, and takes the sign-in as text only'
        @($texts.Values | Where-Object { $_ -match '(?m)^[^#\r\n]*ConvertTo-SecureString' }).Count | Should -Be 0 -Because 'that command is given the text'
    }

    It 'S-SECLOG-2: each way to give a secret as text is named, and the right ways are not' {
        $start = 'function Get-One { param($Secret) $p = [Marshal]::SecureStringToBSTR($Secret); return [Marshal]::PtrToStringBSTR($p) }' + "`n"
        $wrong = [ordered]@{ value = 'function A { Send-It -Value (Get-One $s) }'; variable = 'function A { $a = Get-One $s; $b = "x:$a"; Send-It $b }'
            colon = 'function A { $a = Get-One $s; Send-It -Value:$a }'; pipe = 'function A { $a = Get-One $s; $a | Send-It }'
            member = 'function A { $n = $c.GetNetworkCredential(); New-Object X.Y("LDAP", $n.Password) }'
            made = 'function A { $a = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes((Get-One $s))); Send-It $a }'
            list = 'function A { $a = Get-One $s; $with = @(1, $a); Send-It -Arguments $with }'
            spread = 'function A { $ask = @{ Token = (Get-One $s) }; Send-It @ask }'; sent = '$script:B = { param($s) $t = $s.Password; Send-It $t }'
            further = 'function Get-Two { return "a$(Get-One $s)" } function A { Send-It (Get-Two) }' }
        foreach ($way in $wrong.Keys) {
            $faults = @(Get-HVSecretFaults -Texts @{ 'x.ps1' = ($start + $wrong[$way]) })
            $faults.Count | Should -Be 1 -Because "the way '$way' gives the text"
            $faults[0] | Should -Match '^x\.ps1: (Send-It|New-Object)$'
        }
        $right = [ordered]@{ table = 'function A { $h = @{ Text = (Get-One $s) }; Send-It -Held $h }'; method = 'function A { $x.Send((Get-One $s)) }'
            protected = 'function A { Send-It -Secret $s }'; length = 'function A { $a = Get-One $s; Send-It $a.Length }'
            compared = 'function A { $a = Get-One $s; Send-It ($a -ceq "b") }'
            other = 'function A { $a = 1; Send-It $a } function B { $a = Get-One $s; $a = $null }' }
        foreach ($way in $right.Keys) {
            @(Get-HVSecretFaults -Texts @{ 'x.ps1' = ($start + $right[$way]) }) | Should -BeNullOrEmpty -Because "the way '$way' is right"
        }
    }

    It 'S-SECLOG-3: the four secrets arrive whole on the new way' -Skip:($env:OS -ne 'Windows_NT') {
        $word = 'A-word 1:' + [char]0x00E9 + [char]0x20AC + '"$x`'
        $held = @{ Text = $word }
        $secret = ConvertTo-GuestSecret -Held $held
        $held.Text | Should -BeNullOrEmpty -Because 'the text is let go'
        Get-HVPlainText $secret | Should -BeExactly $word
        (ConvertTo-GuestSecret -Held @{ Text = '' }).Length | Should -Be 0
        $entry = New-DirectoryRootEntry -Root 'dc01.corp.example' -Credential ([pscredential]::new('CORP\adm.one', $secret))
        $field = @([System.DirectoryServices.DirectoryEntry].GetFields('NonPublic, Instance') | Where-Object { $_.FieldType.Name -eq 'NetworkCredential' })
        $field.Count | Should -Be 1
        $field[0].GetValue($entry).Password | Should -BeExactly $word
        $kept = Get-HVPlainText (ConvertTo-FormSecretValue -Name 'Administrator' -Secret $secret)
        [System.Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($kept)) | Should -BeExactly "Administrator:$word"
        Mock Invoke-AzRestMethod { [pscustomobject]@{ StatusCode = 200; Content = '{"keys":[{"keyName":"key1","value":"a+b\/c=="}]}' } }
        $key = Get-HVPlainText (Get-FormWitnessSecret -Place @{ Witness = 'azlnewwitness'; Subscription = 'sub'; Group = 'rg' })
        [System.Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($key)) | Should -BeExactly 'a+b/c=='
        $global:HVSignInText = $word
        Mock Invoke-AzStackHciArcInitialization { "signed in with $ArmAccessToken" }
        foreach ($form in $word, $secret) {
            $global:HVAzureSignIn = $form
            Mock Get-AzAccessToken { @{ Token = $global:HVAzureSignIn } }
            $token = Get-NewArcToken -Tenant 'tenant'
            $token | Should -BeOfType [System.Security.SecureString]
            @(& $script:NewArcRegister 'tenant' 'sub' 'rg' 'eastus' $token) | Should -Be @('signed in with (the sign-in)')
        }
        Should -Invoke Invoke-AzStackHciArcInitialization -Times 2 -Exactly -ParameterFilter { $ArmAccessToken -ceq $global:HVSignInText }
    }
}
