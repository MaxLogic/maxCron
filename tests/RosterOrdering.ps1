function Get-OrdinalRosterValue {
    param([string[]]$Values, [switch]$Unique)

    if ($Values.Count -eq 0) { return }
    $ordered = $Values.Clone()
    [Array]::Sort($ordered, [StringComparer]::Ordinal)
    if (-not $Unique) { return $ordered }

    # Keep case-insensitive duplicate detection while choosing the same
    # representative on both PowerShell hosts.
    $seen = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($value in $ordered) {
        if ($seen.Add($value)) { $value }
    }
}
