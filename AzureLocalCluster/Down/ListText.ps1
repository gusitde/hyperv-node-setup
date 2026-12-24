# The entries of the list of step 17 in words, for the console (task 17.3) and for the page (task 17.9): what a thing is, where it lies, what
# happens to it, and why. Nothing is read here.

# What each kind of entry is, in words.
$script:DownListWords = @{ machine = 'Machine record'; cluster = 'Cluster record'; account = 'Computer account'; dns = 'DNS record'; lock = 'Lock'
    vault = 'Vault'; witness = 'Witness'; group = 'Resource group'; app = 'Registration app'; role = 'Role'; monitor = 'Monitoring rule'
    vm = 'Record of the VM'; bridge = 'Resource bridge'; location = 'Custom location' }

# The name of a thing as a person knows it: an account with its $, a DNS record with the address that it leads to.
function Get-DownListName {
    param($Entry)
    $name = "$($Entry.name)"
    if (-not $name) { $name = 'without a name' }
    if ($Entry.kind -eq 'account' -and "$($Entry.name)") { return "$name`$" }
    if ($Entry.kind -eq 'dns' -and "$($Entry.address)") { return "$name ($($Entry.address))" }
    return $name
}

# Where a thing lies, in words.
function Get-DownListWhere {
    param($Entry)
    $where = "$($Entry.where)"
    if (-not $where -or $Entry.kind -in 'account', 'app', 'group') { return $where }
    if ($Entry.kind -eq 'dns') { return "zone $where" }
    if ($Entry.kind -in 'lock', 'role', 'monitor') { return "on $where" }
    if ($where -like '\\*') { return "share $where" }
    return "resource group $where"
}

# What happens to a thing, in words: which task removes it, or what is left to a person. A task that is a dry run in this version removes
# nothing, and its rows say so (Write-DownListDry says it once more below the table).
function Get-DownListHappens {
    param($Entry)
    if ("$($Entry.goneAt)") { return 'gone' }
    if ("$($Entry.says)" -eq 'remove') {
        if (-not (Test-ChapterTwoTaskReal -Id "$($Entry.task)")) { return "for task $($Entry.task) (dry run)" }
        if ("$($Entry.task)" -eq '17.5') { return 'ended by task 17.5' }
        return "removed by task $($Entry.task)"
    }
    $words = @{ 'left to you' = 'LEFT TO YOU'; 'do not delete' = 'DO NOT DELETE, ASK'; 'keep' = 'KEEP' }
    if ($words.ContainsKey("$($Entry.says)")) { return $words["$($Entry.says)"] }
    return 'NOT CHECKED'
}

# The names in groups, each short enough for one row of the table (90 characters): a longer row would push the last column out of the detail log.
function Get-DownListNameGroups {
    param([string[]]$Names)
    $group = @()
    foreach ($name in $Names) {
        if ($group.Count -gt 0 -and "$($group -join ', '), $name".Length -gt 90) { , $group; $group = @() }
        $group += $name
    }
    if ($group.Count -gt 0) { , $group }
}

# The rows of the table: the things of one kind that lie in one place and meet the same fate stand together, in one row or in a few.
function Get-DownListRows {
    param([object[]]$Entries)
    $rows = [ordered]@{}
    foreach ($one in @($Entries | Where-Object { $_ })) {
        $where = Get-DownListWhere -Entry $one
        $happens = Get-DownListHappens -Entry $one
        $key = "$($one.kind)|$where|$happens"
        if (-not $rows.Contains($key)) { $rows[$key] = @{ Kind = $one.kind; Names = @(); Where = $where; Happens = $happens } }
        $rows[$key].Names += Get-DownListName -Entry $one
    }
    foreach ($row in @($rows.Values)) {
        foreach ($names in @(Get-DownListNameGroups -Names $row.Names)) {
            $word = $script:DownListWords[$row.Kind]
            if (@($names).Count -gt 1) { $word = "$(@($names).Count) x $word" }
            [pscustomobject][ordered]@{ 'What the old cluster left' = "$word $($names -join ', ')"; 'Where' = $row.Where; 'What happens' = $row.Happens }
        }
    }
}

# Why a thing is not removed by a task, in one sentence without its name: who else uses it, and the reason. All of it for the page; $Short for the
# console: four users, and of an id in Azure only its end.
function Get-DownListReason {
    param($Entry, [switch]$Short)
    $parts = @(); $others = @($Entry.others | Where-Object { $_ }); $show = 100
    if ($Short) { $show = 4; $others = @($others -replace '(?i)/subscriptions/\S+?/providers/(?=[^/\s]+/)', '') }
    if ($others.Count -gt 0) { $parts += Get-FirewallFew -Items $others -Show $show }
    if ("$($Entry.why)") { $parts += "$($Entry.why)" }
    return ($parts -join '; ')
}

# The reasons of the things that no task removes, each a sentence for the console. Things with the same reason share one.
function Get-DownListReasons {
    param([object[]]$Entries)
    $all = [ordered]@{}
    foreach ($one in @($Entries | Where-Object { $_ -and "$($_.says)" -ne 'remove' -and -not "$($_.goneAt)" })) {
        $key = "$($script:DownListWords[$one.kind])|$(Get-DownListHappens -Entry $one)|$(Get-DownListReason -Entry $one -Short)"
        if (-not $all.Contains($key)) { $all[$key] = @() }
        $all[$key] += Get-DownListName -Entry $one
    }
    foreach ($key in @($all.Keys)) {
        $word, $happens, $why = $key -split '\|', 3
        $text = "$word $($all[$key] -join ', '): $happens"
        if ($why) { $text = "${text}: $why" }
        "$($text.TrimEnd('.'))."
    }
}
