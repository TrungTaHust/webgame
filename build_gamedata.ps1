# Build gamedata.json with CORRECT ordering following ALL_* concat expressions
$ErrorActionPreference = 'Stop'
$src4 = "c:\Users\123\Desktop\webgame\ebf4_src\scripts"
$src5 = "c:\Users\123\Desktop\webgame\ebf5_src\scripts"

function Read-Raw($p) { [System.IO.File]::ReadAllText($p) }

function Build-VarNameMap([string]$content) {
    $map = @{}
    $rx = [regex]'(?s)var\s+(\w+)\s*:\s*[\w.]+\s*=\s*new\s+[\w.]+\s*\(\s*\{(?<body>.*?)\n\s*\}\s*\)\s*;'
    foreach ($m in $rx.Matches($content)) {
        $var = $m.Groups[1].Value
        $body = $m.Groups['body'].Value
        $nm = [regex]::Match($body, '"name"\s*:\s*\[\s*"([^"]+)"')
        if ($nm.Success) { $map[$var] = $nm.Groups[1].Value }
    }
    return $map
}

function Build-SidMap([string]$content) {
    $map = @{}
    $rx = [regex]'(?s)var\s+(\w+)\s*:\s*[\w.]+\s*=\s*new\s+[\w.]+\s*\(\s*\{(?<body>.*?)\n\s*\}\s*\)\s*;'
    foreach ($m in $rx.Matches($content)) {
        $var = $m.Groups[1].Value
        $body = $m.Groups['body'].Value
        $sid = [regex]::Match($body, '"SID"\s*:\s*"([^"]+)"')
        if ($sid.Success) { $map[$var] = $sid.Groups[1].Value } else { $map[$var] = $var }
    }
    return $map
}

function Build-ListMap([string]$content) {
    $map = @{}
    $rx = [regex]'var\s+(\w+)\s*:\s*Array\s*=\s*\[([^\]]*)\]\s*;'
    foreach ($m in $rx.Matches($content)) {
        $name = $m.Groups[1].Value
        $items = $m.Groups[2].Value -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ -and $_ -notmatch '^"' -and $_ -match '^[A-Za-z_]\w*$' }
        $map[$name] = @($items)
    }
    return $map
}

function Get-AllExpr([string]$content, [string]$allName) {
    $m = [regex]::Match($content, ("(?s)var\s+" + $allName + "\s*:\s*Array\s*=\s*(.+?);"))
    if (-not $m.Success) { return $null }
    return $m.Groups[1].Value
}

function Expand-Expr([string]$expr, $listMap, $varNameMap) {
    $result = New-Object System.Collections.Generic.List[string]
    $script:Unresolved = New-Object System.Collections.Generic.List[string]
    if (-not $expr) { return $result }
    $tokens = [regex]::Matches($expr, '(\w+)|(\[[^\]]*\])')
    foreach ($t in $tokens) {
        if ($t.Groups[2].Success) {
            $inner = $t.Groups[2].Value.Trim('[', ']')
            foreach ($el in ($inner -split ',')) {
                $el = $el.Trim()
                if ($el -match '^[A-Za-z_]\w*$') {
                    if ($varNameMap[$el]) { $result.Add($varNameMap[$el]) } else { $result.Add($el) }
                }
            }
        } else {
            $ident = $t.Groups[1].Value
            if ($ident -eq 'concat') { continue }
            if ($listMap.ContainsKey($ident)) {
                foreach ($el in $listMap[$ident]) {
                    if ($varNameMap[$el]) { $result.Add($varNameMap[$el]) }
                    else { $result.Add($el) }
                }
            } else {
                $script:Unresolved.Add($ident)
            }
        }
    }
    return $result
}

# ---- EBF4 ----
$it4 = Read-Raw "$src4\Items.as"
$eq4 = Read-Raw "$src4\Equips.as"
$sp4 = Read-Raw "$src4\Spells.as"

$it4Names = Build-VarNameMap $it4
$eq4Names = Build-VarNameMap $eq4
$sp4Names = Build-VarNameMap $sp4
Write-Host ("EBF4 name maps: items:{0} equips:{1} spells:{2}" -f $it4Names.Count, $eq4Names.Count, $sp4Names.Count)
$it4Lists = Build-ListMap $it4
$eq4Lists = Build-ListMap $eq4
$sp4Lists = Build-ListMap $sp4

$e4items  = Expand-Expr (Get-AllExpr $it4 'ALL_ITEMS')  $it4Lists $it4Names
$e4equips = Expand-Expr (Get-AllExpr $eq4 'ALL_EQUIPS') $eq4Lists $eq4Names
$e4spells = Expand-Expr (Get-AllExpr $sp4 'ALL_SPELLS') $sp4Lists $sp4Names

Write-Host ("EBF4 ordered items:{0} equips:{1} spells:{2}" -f $e4items.Count, $e4equips.Count, $e4spells.Count)
Write-Host ("  items first4: " + (($e4items  | Select-Object -First 4) -join ', '))
Write-Host ("  equips first4: " + (($e4equips | Select-Object -First 4) -join ', '))
Write-Host ("  spells first4: " + (($e4spells | Select-Object -First 4) -join ', '))
Write-Host ("  EBF4 unresolved expr idents: " + (($script:Unresolved | Select-Object -Unique) -join ', '))

# ---- EBF5 ----
$it5 = Read-Raw "$src5\Items.as"
$eq5 = Read-Raw "$src5\Equips.as"
$sp5 = Read-Raw "$src5\Spells.as"

$it5Sids = Build-SidMap $it5
$eq5Sids = Build-SidMap $eq5
$sp5Sids = Build-SidMap $sp5
Write-Host ("EBF5 SID maps: items:{0} equips:{1} spells:{2}" -f $it5Sids.Count, $eq5Sids.Count, $sp5Sids.Count)

function Build-TextNameMap([string]$path, [string[]]$patterns) {
    $c = Read-Raw $path
    $map = @{}
    foreach ($p in $patterns) {
        foreach ($m in [regex]::Matches($c, $p)) { $map[$m.Groups[1].Value] = $m.Groups[2].Value }
    }
    return $map
}

$it5Text = Build-TextNameMap "$src5\text\english\items.as"  @('var\s+(\w+)\s*:\s*Object\s*=\s*\{[^}]*?"name"\s*:\s*"([^"]+)"')
$eq5Text = Build-TextNameMap "$src5\text\english\equips.as" @('var\s+(\w+)\s*:\s*Array\s*=\s*\[\s*"([^"]+)"')
$sp5Text = Build-TextNameMap "$src5\text\english\skills.as" @(
    'var\s+(\w+)\s*:\s*Array\s*=\s*\[\s*"([^"]+)"',
    'var\s+(\w+)\s*:\s*Object\s*=\s*\{[^}]*?"name"\s*:\s*"([^"]+)"'
)

function Resolve-Map($sidMap, $textMap) {
    $r = @{}
    foreach ($k in $sidMap.Keys) {
        $sid = $sidMap[$k]
        $n = $textMap[$sid]
        if (-not $n) { $n = $sid }
        $r[$k] = ($n -replace "\\'", "'")
    }
    return $r
}

$it5Names = Resolve-Map $it5Sids $it5Text
$eq5Names = Resolve-Map $eq5Sids $eq5Text
$sp5Names = Resolve-Map $sp5Sids $sp5Text

$it5Lists = Build-ListMap $it5
$eq5Lists = Build-ListMap $eq5
$sp5Lists = Build-ListMap $sp5

$e5items  = Expand-Expr (Get-AllExpr $it5 'ALL_ITEMS')  $it5Lists $it5Names
$e5equips = Expand-Expr (Get-AllExpr $eq5 'ALL_EQUIPS') $eq5Lists $eq5Names
$e5spells = Expand-Expr (Get-AllExpr $sp5 'ALL_SPELLS') $sp5Lists $sp5Names

Write-Host ("EBF5 ordered items:{0} equips:{1} spells:{2}" -f $e5items.Count, $e5equips.Count, $e5spells.Count)
Write-Host ("  items first4: " + (($e5items  | Select-Object -First 4) -join ', '))
Write-Host ("  equips first4: " + (($e5equips | Select-Object -First 4) -join ', '))
Write-Host ("  spells first4: " + (($e5spells | Select-Object -First 4) -join ', '))
Write-Host ("  EBF5 unresolved expr idents: " + (($script:Unresolved | Select-Object -Unique) -join ', '))

# ---- Compare with actual save array lengths ----
$s4 = Get-Content "c:\Users\123\Desktop\webgame\saves\ebf4_decoded\EBF4_file1.json" -Raw | ConvertFrom-Json
$s5 = Get-Content "c:\Users\123\Desktop\webgame\saves\ebf5_decoded\file1.json" -Raw | ConvertFrom-Json
Write-Host ("SAVE lens EBF4 items:{0} equips:{1} spells:{2}" -f $s4.itemQuantities.Count, $s4.equipLevels.Count, $s4.spellLevels.Count)
Write-Host ("SAVE lens EBF5 items:{0} equips:{1} spells:{2}" -f $s5.itemQuantities.Count, $s5.equipLevels.Count, $s5.spellLevels.Count)

# ---- Write JSON ----
$out = @{
    ebf4 = @{ items=[string[]]$e4items;  equips=[string[]]$e4equips;  spells=[string[]]$e4spells }
    ebf5 = @{ items=[string[]]$e5items;  equips=[string[]]$e5equips;  spells=[string[]]$e5spells }
} | ConvertTo-Json -Depth 5 -Compress

Set-Content "c:\Users\123\Desktop\webgame\gamedata.json" $out -Encoding UTF8
Write-Host ("SAVED gamedata.json bytes:" + (Get-Item 'c:\Users\123\Desktop\webgame\gamedata.json').Length)
