# The loader of the test helpers. Every test file starts with
#     BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
# It dot-sources the helper files (global stubs, the world, the mocks) and then the parts of the
# module, so the product's functions live in the scope of the test file. ASCII only.

$global:HVRoot = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '../..')).Path

# The real commands that the mocks hand over to, taken once before anything is mocked.
if (-not $global:RealJoinPath) {
    $global:RealJoinPath = Get-Command -Name Join-Path -CommandType Cmdlet
    $global:RealNewItem = Get-Command -Name New-Item -CommandType Cmdlet
    $global:RealGetCommand = Get-Command -Name Get-Command -CommandType Cmdlet
    $global:RealGetChildItem = Get-Command -Name Get-ChildItem -CommandType Cmdlet
    $global:RealRemoveItem = Get-Command -Name Remove-Item -CommandType Cmdlet
    $global:RealTestPath = Get-Command -Name Test-Path -CommandType Cmdlet
}
if ($null -eq $global:HVComputerBefore) { $global:HVComputerBefore = "$env:COMPUTERNAME" }

# The part files of the module, in the order the module loads them.
function global:Get-HVSourceFiles {
    $module = Join-Path $global:HVRoot 'HyperVNode'
    $files = & $global:RealGetChildItem -LiteralPath $module -Recurse -Filter '*.ps1' | Sort-Object FullName
    return @($files | ForEach-Object { $_.FullName })
}

# The whole code as one text (the launcher, then every part), for the tests that read the code.
function global:Get-HVSourceText {
    $files = @(Join-Path $global:HVRoot 'Setup-HyperVNode.ps1') + @(Get-HVSourceFiles)
    return ((@($files) | ForEach-Object { [System.IO.File]::ReadAllText($_) }) -join "`n")
}

foreach ($helper in 'Log', 'Stubs.Storage', 'Stubs.Network', 'Stubs.HyperV', 'Stubs.System', 'World', 'World.Session',
    'World.Builders', 'World.EndState', 'World.Cluster', 'Mocks', 'Mocks.Console', 'Mocks.Files', 'Mocks.Storage',
    'Mocks.System', 'Mocks.Network', 'Mocks.Switch', 'Mocks.HyperV', 'Mocks.VM', 'Mocks.Cluster') {
    . (Join-Path $PSScriptRoot "$helper.ps1")
}
# What the parts of steps 17 and 18 bring is named by the helper file of each of them (S-C2DRY-8 reads the three): the wizard's own
# functions with a changing verb, what a part file may call (a table: part file = commands), and the tasks that do their work for real.
$global:HVDownOwn = @(); $global:HVDownMay = @{}; $global:HVRealMore = @()
# Further helpers by subject: every file Extra.<Subject>.ps1 in this folder, in name order.
foreach ($extra in @(& $global:RealGetChildItem -LiteralPath $PSScriptRoot -Filter 'Extra.*.ps1' | Sort-Object Name)) { . $extra.FullName }
foreach ($part in (Get-HVSourceFiles)) { . $part }

# The counter of empty answers is $script:EmptyAnswers of the product (Core/Console.ps1). It lives in the
# scope where the parts were dot-sourced, which is this scope: these two blocks read and set it from there.
$global:HVEmptyGet = { return [int]$script:EmptyAnswers }
$global:HVEmptySet = { param([int]$Value) $script:EmptyAnswers = $Value }
$global:HVTypedAdd = { $script:TypedAnswers = [int]$script:TypedAnswers + 1 }
function global:Get-HVEmptyAnswers { return [int](& $global:HVEmptyGet) }
function global:Set-HVEmptyAnswers { param([int]$Value) & $global:HVEmptySet $Value }

# For AfterAll of a test file: the computer name that Reset-HV changed comes back, and the temp folder of the test goes.
function global:Restore-HVEnvironment { $env:COMPUTERNAME = $global:HVComputerBefore; Remove-HVFolder }
