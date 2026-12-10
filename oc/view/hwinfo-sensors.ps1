# Reads HWiNFO's shared memory (Global\HWiNFO_SENS_SM2) and prints sensor readings.
# -Filter: regex on "sensor | label"; -Csv: write all readings to a file.
param([string]$Filter = '.', [string]$Csv)
try { $mmf = [IO.MemoryMappedFiles.MemoryMappedFile]::OpenExisting('Global\HWiNFO_SENS_SM2', [IO.MemoryMappedFiles.MemoryMappedFileRights]::Read) }
catch { throw 'HWiNFO shared memory not found: start HWiNFO (sensors) with Shared Memory Support on.' }
$acc = $mmf.CreateViewAccessor(0, 0, [IO.MemoryMappedFiles.MemoryMappedFileAccess]::Read)
function Str([long]$off, [int]$len) {
    $b = New-Object byte[] $len; [void]$acc.ReadArray($off, $b, 0, $len)
    $n = [Array]::IndexOf($b, [byte]0); if ($n -lt 0) { $n = $len }
    [Text.Encoding]::Default.GetString($b, 0, $n)
}
$sig = $acc.ReadUInt32(0)
if ($sig -eq 0x44414544) { throw 'HWiNFO shared memory is marked DEAD (HWiNFO stopped sharing).' }
$offS = $acc.ReadUInt32(20); $sizeS = $acc.ReadUInt32(24); $numS = $acc.ReadUInt32(28)
$offR = $acc.ReadUInt32(32); $sizeR = $acc.ReadUInt32(36); $numR = $acc.ReadUInt32(40)
$sensors = foreach ($i in 0..($numS - 1)) {
    # Original name at +8; HWiNFO32 leaves it empty and fills the user name at +136
    $n = Str ($offS + $i * $sizeS + 8) 128
    if (-not $n) { $n = Str ($offS + $i * $sizeS + 136) 128 }
    $n
}
$rows = foreach ($i in 0..($numR - 1)) {
    $o = $offR + $i * $sizeR
    $si = $acc.ReadUInt32($o + 4)
    [pscustomobject]@{
        Sensor = $sensors[$si]
        Label  = Str ($o + 12) 128
        Unit   = Str ($o + 268) 16
        Value  = [math]::Round($acc.ReadDouble($o + 284), 3)
        Min    = [math]::Round($acc.ReadDouble($o + 292), 3)
        Max    = [math]::Round($acc.ReadDouble($o + 300), 3)
        Avg    = [math]::Round($acc.ReadDouble($o + 308), 3)
    }
}
$acc.Dispose(); $mmf.Dispose()
if ($Csv) { $rows | Export-Csv $Csv }
$rows | Where-Object { "$($_.Sensor) | $($_.Label)" -match $Filter }
