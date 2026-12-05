# Catalog.psm1 - load the tweak catalog, resolve it against a build profile, print / test the plan.
# Compatible with Windows PowerShell 5.1 and PowerShell 7.

Set-StrictMode -Version 2.0

# Allowed values for every profile option. First value in each list is the default.
$script:ProfileSchema = [ordered]@{
    Gaming           = @('On', 'Off')
    Updates          = @('SecurityOnly', 'On', 'Manual', 'Off')
    Defender         = @('Configured', 'Removed')
    VBS              = @('On', 'Off')
    Power            = @('Desktop', 'Laptop')
    Edge             = @('Remove', 'Keep')
    WebView2         = @('Keep', 'Remove')
    Location         = @('Off', 'On')
    DeviceEncryption = @('Allow', 'Prevent')
    Account          = @('Local', 'Microsoft')
    PostInstall      = @('On', 'Off')
}

function Get-G11ProfileSchema { $script:ProfileSchema }

function New-G11Profile {
    param([hashtable]$Values = @{})
    $p = [ordered]@{}
    foreach ($k in $script:ProfileSchema.Keys) {
        if ($Values.ContainsKey($k) -and $Values[$k]) { $p[$k] = [string]$Values[$k] }
        else { $p[$k] = $script:ProfileSchema[$k][0] }
        if ($script:ProfileSchema[$k] -notcontains $p[$k]) {
            throw "Invalid value '$($p[$k])' for $k. Allowed: $($script:ProfileSchema[$k] -join ', ')"
        }
    }
    $p
}

# Combinations that would break the Gaming promise are rejected outright, never silently changed.
function Test-G11Profile {
    param([System.Collections.IDictionary]$Profile)
    $errors = @()
    if ($Profile.Gaming -eq 'On' -and $Profile.Updates -eq 'Off') {
        $errors += "Updates=Off needs Gaming=Off: hard-blocking Windows Update (WSUS redirect / DoNotConnect policies) can break Microsoft Store and Gaming Services downloads. Use Updates=Manual instead."
    }
    if ($Profile.Gaming -eq 'On' -and $Profile.Defender -eq 'Removed') {
        $errors += "Defender=Removed is only offered with Gaming=Off (agreed design). Use Defender=Configured, which keeps AV on but turns off cloud reporting."
    }
    if ($Profile.WebView2 -eq 'Remove' -and $Profile.Edge -eq 'Keep') {
        $errors += "WebView2=Remove needs Edge=Remove: it also removes EdgeUpdate, which the Edge browser needs for its updates (and which would reinstall WebView2)."
    }
    $errors
}

function Import-G11Catalog {
    param([string]$Path)
    $cat = @{}
    foreach ($f in Get-ChildItem -Path $Path -Filter '*.psd1' | Sort-Object Name) {
        $data = Import-PowerShellDataFile -Path $f.FullName
        foreach ($section in $data.Keys) {
            if (-not $cat.ContainsKey($section)) { $cat[$section] = @() }
            foreach ($e in $data[$section]) {
                if ($section -ne 'GamingProtected') { $e['_file'] = $f.Name }
                $cat[$section] += , $e
            }
        }
    }
    # Duplicate Ids are a catalog bug.
    $ids = @{}
    foreach ($section in $cat.Keys) {
        if ($section -eq 'GamingProtected') { continue }
        foreach ($e in $cat[$section]) {
            if (-not $e.ContainsKey('Id')) { throw "Catalog entry without Id in section $section ($($e['_file']))" }
            if ($ids.ContainsKey($e.Id)) { throw "Duplicate catalog Id '$($e.Id)' ($($e['_file']) and $($ids[$e.Id]))" }
            $ids[$e.Id] = $e['_file']
        }
    }
    $cat
}

# An entry applies when every key in its When table matches the profile.
function Test-G11When {
    param([hashtable]$Entry, [System.Collections.IDictionary]$Profile)
    if (-not $Entry.ContainsKey('When') -or -not $Entry.When) { return $true }
    foreach ($k in $Entry.When.Keys) {
        if (-not $Profile.Contains($k)) { throw "Entry $($Entry.Id): unknown profile key '$k' in When" }
        if (@($Entry.When[$k]) -notcontains $Profile[$k]) { return $false }
    }
    $true
}

function Resolve-G11Plan {
    param([hashtable]$Catalog, [System.Collections.IDictionary]$Profile)
    $plan = [ordered]@{ Included = [ordered]@{}; Skipped = @() }
    foreach ($section in @('Appx', 'Capabilities', 'Packages', 'Paths', 'Registry', 'Services', 'Tasks', 'Specialize', 'FirstLogon', 'PostInstall')) {
        $plan.Included[$section] = @()
        if (-not $Catalog.ContainsKey($section)) { continue }
        foreach ($e in $Catalog[$section]) {
            if (Test-G11When -Entry $e -Profile $Profile) { $plan.Included[$section] += , $e }
            else {
                $why = ($e.When.Keys | ForEach-Object { "$_=$(@($e.When[$_]) -join '|')" }) -join ', '
                $plan.Skipped += , [pscustomobject]@{ Section = $section; Id = $e.Id; NeedsProfile = $why }
            }
        }
    }
    $plan
}

# Guard rail: with Gaming=On nothing in the plan may touch the protected list.
function Test-G11GamingSafety {
    param([hashtable]$Catalog, [System.Collections.IDictionary]$Plan, [System.Collections.IDictionary]$Profile)
    $violations = @()
    if ($Profile.Gaming -ne 'On') { return $violations }
    $prot = @{}
    foreach ($p in $Catalog.GamingProtected) { foreach ($k in $p.Keys) { $prot[$k] = @($p[$k]) } }
    # WebView2=Remove is an explicit choice to drop WebView2 even with Gaming=On (the Xbox app and Game Bar
    # widgets that need it stop working); every other protection still applies.
    if ($Profile.Contains('WebView2') -and $Profile.WebView2 -eq 'Remove') { $prot.Paths = @($prot.Paths | Where-Object { $_ -notmatch 'WebView' }) }

    foreach ($e in $Plan.Included.Appx) {
        foreach ($name in $prot.Appx) { if ($e.Name -eq $name) { $violations += "Appx '$name' removed by $($e.Id)" } }
    }
    foreach ($e in $Plan.Included.Services) {
        if ($prot.Services -contains $e.Name -and [int]$e.Start -eq 4) { $violations += "Service '$($e.Name)' disabled by $($e.Id)" }
    }
    foreach ($e in $Plan.Included.Paths) {
        foreach ($pp in $prot.Paths) { if ($e.Path -like "$pp*") { $violations += "Path '$pp' deleted by $($e.Id)" } }
    }
    foreach ($e in $Plan.Included.Registry) {
        if (-not $e.ContainsKey('Name') -or -not $e.ContainsKey('Data')) { continue }   # key deletes / value deletes
        $full = ('{0}\{1}\{2}' -f $e.Hive, $e.Key, $e.Name)
        foreach ($rule in $prot.Registry) {
            # rule format: 'HIVE\Key\Name=forbiddenData'
            $parts = $rule -split '=', 2
            if ($full -eq $parts[0] -and "$($e.Data)" -eq $parts[1]) { $violations += "Registry '$($parts[0])=$($parts[1])' set by $($e.Id)" }
        }
    }
    foreach ($e in $Plan.Included.Tasks) {
        foreach ($t in $prot.Tasks) { if (("$($e.Path)$($e.Name)") -like "$t*") { $violations += "Task '$t' disabled by $($e.Id)" } }
    }
    $violations
}

function Format-G11Plan {
    param([System.Collections.IDictionary]$Plan, [System.Collections.IDictionary]$Profile)
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.AppendLine('Profile:')
    foreach ($k in $Profile.Keys) { [void]$sb.AppendLine(('  {0,-17} {1}' -f $k, $Profile[$k])) }
    foreach ($section in $Plan.Included.Keys) {
        $items = $Plan.Included[$section]
        [void]$sb.AppendLine('')
        [void]$sb.AppendLine(('== {0} ({1})' -f $section, @($items).Count))
        foreach ($e in $items) {
            switch ($section) {
                'Appx'         { $d = "remove appx $($e.Name)" }
                'Capabilities' { $d = "remove capability $($e.Name)*" }
                'Packages'     { $d = "remove package $($e.Name)*" }
                'Paths'        { $d = "delete $($e.Path)" }
                'Registry'     {
                    if ($e.ContainsKey('Delete') -and $e.Delete) { $d = "delete key $($e.Hive)\$($e.Key)" }
                    elseif ($e.ContainsKey('DeleteValue') -and $e.DeleteValue) { $d = "delete value $($e.Hive)\$($e.Key)\$($e.Name)" }
                    else { $d = "$($e.Hive)\$($e.Key)\$($e.Name) = $($e.Data)" }
                }
                'Services'     { $d = "service $($e.Name) Start=$($e.Start)" }
                'Tasks'        { $d = "disable task $($e.Path)$($e.Name)" }
                default        { $d = $e.Note }
            }
            [void]$sb.AppendLine(('  [{0}] {1}' -f $e.Id, $d))
        }
    }
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine(('== Skipped for this profile ({0})' -f @($Plan.Skipped).Count))
    foreach ($s in $Plan.Skipped) { [void]$sb.AppendLine(('  [{0}] needs {1}' -f $s.Id, $s.NeedsProfile)) }
    $sb.ToString()
}

Export-ModuleMember -Function Get-G11ProfileSchema, New-G11Profile, Test-G11Profile, Import-G11Catalog, Resolve-G11Plan, Test-G11GamingSafety, Format-G11Plan, Test-G11When
