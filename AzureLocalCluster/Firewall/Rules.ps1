# What the firewall must allow for the cluster of the plan, as rules for the people of the firewall: task 13.6 writes
# them into the firewall report, above the table of every address. They restate what the lines of task 13.4 test
# (Firewall/Lines.ps1), with the addresses of the plan as the source, and they follow Microsoft's page on the firewall
# requirements of Azure Local: outbound on the ports of the two lists, no inspection of the encrypted traffic, a time
# source, a proxy of a kind that Azure Local takes, and the ports between the servers. Nothing here is read from a
# server, and nothing is changed: the rules are words for a person, never a setting that the wizard makes.

# Where the traffic comes from: every server of the plan, and the six addresses of the cluster's services, which
# carry services that go out to Azure through the same gateway.
function Get-FirewallRuleSource {
    param($File)
    $servers = @($File.servers | Where-Object { $_ } | ForEach-Object { "$($_.name) ($($_.address))" })
    $text = "the servers $($servers -join ', ')"
    if ("$($File.network.servicesFirst)") { $text += "; the cluster's services $($File.network.servicesFirst) to $($File.network.servicesLast)" }
    return $text
}

# One list as a rule: its addresses, the ports its rows name, and how many rows hold a star or a placeholder.
function Get-FirewallListRule {
    param([string]$Rule, [string]$Line, [string]$From, [string]$Name, [object[]]$Rows)
    $targets = @($Rows | ForEach-Object { ConvertTo-FirewallTarget -Row $_ })
    $ports = @($targets | Where-Object { $_.Kind -ne 'time' } | ForEach-Object { [int]$_.Port } | Sort-Object -Unique) -join ', '
    $stars = @($targets | Where-Object { $_.Kind -eq 'name' }).Count
    $note = "Outbound only: nothing comes in from there. Each row is in the table below (line $Line)."
    if ($stars -gt 0) { $note += " $stars row(s) hold a star or a placeholder: allow them by their name pattern." }
    return [pscustomobject]@{ Rule = $Rule; From = $From; To = "the $($Rows.Count) row(s) of $Name"; Port = "TCP $ports"; Note = $note }
}

# The rules of the plan, one row each. $File: the parameters file. $Lists: the two lists (Get-ChapterTwoEndpoints).
function Get-FirewallRuleRows {
    param($File, $Lists)
    $from = Get-FirewallRuleSource -File $File
    $time = @($File.network.timeServers | Where-Object { $_ }) -join ', '
    if (-not $time) { $time = 'the time source of each server' }
    $rows = @(Get-FirewallListRule -Rule 'To Azure' -Line 'W-2' -From $from -Name "Microsoft's list for $($Lists.Region.Text)" -Rows @($Lists.RegionRows))
    $rows += Get-FirewallListRule -Rule 'To the maker of the servers' -Line 'W-3' -From $from -Name "the list of $($Lists.Maker.Name)" -Rows @($Lists.MakerRows)
    $rows += [pscustomobject]@{ Rule = 'Encrypted traffic'; From = $from; To = 'every address of the two lists'; Port = 'TCP 443'
        Note = 'Not opened on the way: Azure Local takes no inspection of HTTPS. Line W-1 reads it.' }
    $rows += [pscustomobject]@{ Rule = 'Time'; From = $from; To = $time; Port = 'UDP 123'; Note = 'The time service. Line W-5 reads it.' }
    $rows += [pscustomobject]@{ Rule = 'Between the servers'; From = 'every server of the plan'; To = 'every other server of the plan'
        Port = 'TCP 445, 5985'; Note = 'In both directions. Line W-7 reads it. TCP 30301 between the nodes cannot be tried before the install.' }
    $rows += [pscustomobject]@{ Rule = 'A proxy, where one is used'; From = $from; To = 'the proxy'; Port = 'as the proxy listens'
        Note = ('It asks no sign-in, is not chosen by a script, has no name that ends in .local; its bypass list holds the servers, ' +
            'the cluster and the six addresses. Line W-6 reads it.') }
    return $rows
}
