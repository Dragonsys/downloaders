# MyMiniFactory - Optional: Extract all archives
# Extracts every .zip (and .7z/.rar if 7-Zip is installed) in the model folders.
#
# Default: each archive goes into its own "<archive name>_extracted" folder next
# to it, so files from different archives can never overwrite each other, and
# already-extracted archives are skipped on later runs.
#
# WARNING: with $DELETE_AFTER_EXTRACT = $true the archives are removed after a
# successful extraction. The checker (3_mmf_check_and_download.sh) looks for the
# archives and will then report them as missing again (in missing_downloads.txt) - it only
# checks the models in model_ids.txt, so this matters for models you're still working on.
#
# $LOCAL_STAGING = $true copies each archive to a local temp folder, extracts it
# there, and then uses robocopy to move the files to the destination. On a NAS /
# network share this is usually much faster than extracting straight onto it.
#
# PowerShell 7 (pwsh) is recommended: Windows PowerShell 5.1 fails on paths
# longer than 260 characters. If 7-Zip is installed it is used instead, which
# avoids that limit and is much faster.

# ============================================================================
# CONFIGURATION
# ============================================================================
# Folder to search for archives. Empty = the "models" folder next to this script,
# or put a full path here, e.g. 'D:\MyMiniFactory\models' or 'D:\LootStudios'.
$BASE_PATH = ''

# $false = extract into "<archive>_extracted" folders (recommended)
# $true  = extract straight into the model folder; files with the same name
#          are OVERWRITTEN and every archive is re-extracted on each run
#          (unless $DELETE_AFTER_EXTRACT removes it)
$EXTRACT_IN_PLACE = $false

# $true = delete the archive (all parts, for multi-part .rar) after it was
#         extracted (and, with staging, moved) without errors
$DELETE_AFTER_EXTRACT = $false

# $true = extract on a local disk first, then robocopy the files to the destination
$LOCAL_STAGING = $false
# Local working folder for staging (needs room for the largest archive + its contents)
$LOCAL_STAGING_PATH = Join-Path $env:TEMP 'mmf_extract_staging'
# Robocopy threads for the move back to the share (1-128)
$ROBOCOPY_THREADS = 16

# Path to 7-Zip (optional). Needed for .7z and .rar files.
$SEVEN_ZIP = "C:\Program Files\7-Zip\7z.exe"
# ============================================================================

# The script's folder; when the script is pasted into the console instead of run as a file there
# is none, so the current folder (the one shown in the prompt) is used.
$SCRIPT_DIR = if ($PSScriptRoot) { $PSScriptRoot } else { (Get-Location).Path }
if (-not $BASE_PATH) { $BASE_PATH = Join-Path $SCRIPT_DIR 'models' }

Add-Type -AssemblyName System.IO.Compression.FileSystem

# Extract a .zip using literal paths (Expand-Archive mishandles [ ] in folder names).
# Refuses entries that would write outside the destination folder.
function Expand-ZipLiteral([string]$zipPath, [string]$dest) {
    $zip = [System.IO.Compression.ZipFile]::OpenRead($zipPath)
    try {
        $sep = [System.IO.Path]::DirectorySeparatorChar
        $destFull = [System.IO.Path]::GetFullPath($dest).TrimEnd('\', '/') + $sep
        foreach ($entry in $zip.Entries) {
            $target = [System.IO.Path]::GetFullPath([System.IO.Path]::Combine($destFull, $entry.FullName))
            if (-not $target.StartsWith($destFull, [System.StringComparison]::OrdinalIgnoreCase)) {
                throw "Unsafe path inside archive: $($entry.FullName)"
            }
            if ($entry.FullName.EndsWith('/') -or $entry.FullName.EndsWith('\')) {
                [void][System.IO.Directory]::CreateDirectory($target)
                continue
            }
            [void][System.IO.Directory]::CreateDirectory([System.IO.Path]::GetDirectoryName($target))
            [System.IO.Compression.ZipFileExtensions]::ExtractToFile($entry, $target, $true)
        }
    } finally {
        $zip.Dispose()
    }
}

# Returns every file belonging to an archive: just the file itself, or all
# "name.partN.rar" volumes for a multi-part rar (given its first part).
function Get-ArchiveParts([System.IO.FileInfo]$archive) {
    if ($archive.Name -match '^(.*)\.part0*1\.rar$') {
        $prefix = [regex]::Escape($Matches[1])
        return @(Get-ChildItem -LiteralPath $archive.DirectoryName -File -Force |
                 Where-Object { $_.Name -match "^$prefix\.part\d+\.rar$" })
    }
    return @($archive)
}

# Robocopy breaks on a quoted path ending in "\" and on bare "X:" - normalise.
function Format-RoboPath([string]$p) {
    $p = $p.TrimEnd('\')
    if ($p -match '^[A-Za-z]:$') { $p += '\.' }
    return $p
}

# Move everything from $src into $dst (merging/overwriting) with robocopy.
function Move-WithRobocopy([string]$src, [string]$dst) {
    $output = & robocopy (Format-RoboPath $src) (Format-RoboPath $dst) /E /MOVE /IS /IT `
                         "/MT:$ROBOCOPY_THREADS" /R:3 /W:5 /NP /NFL /NDL /NJH /NJS
    # Robocopy exit codes 0-7 = success, 8+ = at least one failure
    if ($LASTEXITCODE -ge 8) {
        $msg = ($output | Where-Object { $_ -match 'ERROR' } | Select-Object -First 3) -join ' '
        throw "robocopy exit code $LASTEXITCODE. $msg"
    }
}

Write-Host "MyMiniFactory - Extract Archives" -ForegroundColor Cyan
Write-Host "================================" -ForegroundColor Cyan
Write-Host ""

if (-not (Test-Path -LiteralPath $BASE_PATH)) {
    Write-Host "ERROR: Base path does not exist: $BASE_PATH" -ForegroundColor Red
    exit 1
}

$use7z = Test-Path -LiteralPath $SEVEN_ZIP
$extensions = if ($use7z) { @('.zip', '.7z', '.rar') } else { @('.zip') }
Write-Host "Extractor: $(if ($use7z) { '7-Zip' } else { 'built-in (.zip only - install 7-Zip for .7z/.rar)' })" -ForegroundColor Gray
Write-Host "Mode: $(if ($EXTRACT_IN_PLACE) { 'in place (overwrites)' } else { 'separate _extracted folders' })" -ForegroundColor Gray
Write-Host "Staging: $(if ($LOCAL_STAGING) { "local ($LOCAL_STAGING_PATH) + robocopy" } else { 'off (extract directly)' })" -ForegroundColor Gray
Write-Host "Delete archives after extraction: $DELETE_AFTER_EXTRACT" -ForegroundColor $(if ($DELETE_AFTER_EXTRACT) { 'Yellow' } else { 'Gray' })
Write-Host ""

# Later volumes of multi-part rars (.part2.rar, ...) are handled with their first part.
$archives = @(Get-ChildItem -LiteralPath $BASE_PATH -File -Recurse -Force |
              Where-Object { $extensions -contains $_.Extension.ToLower() } |
              Where-Object { $_.Name -notmatch '\.part0*([2-9]|[1-9]\d+)\.rar$' })   # not part1/part01/part001

if (-not $use7z) {
    $unsupported = @(Get-ChildItem -LiteralPath $BASE_PATH -File -Recurse -Force |
                     Where-Object { @('.7z', '.rar') -contains $_.Extension.ToLower() })
    if ($unsupported.Count -gt 0) {
        Write-Host "Note: $($unsupported.Count) .7z/.rar file(s) will be skipped because 7-Zip was not found at $SEVEN_ZIP" -ForegroundColor Yellow
        Write-Host ""
    }
}

$total = $archives.Count
if ($total -eq 0) { Write-Host "No archives found in $BASE_PATH" -ForegroundColor Yellow; exit 0 }
Write-Host "Found $total archive(s)" -ForegroundColor Green
Write-Host ""

if ($LOCAL_STAGING) { [void][System.IO.Directory]::CreateDirectory($LOCAL_STAGING_PATH) }

$current = 0; $ok = 0; $skipped = 0; $failed = 0; $deleted = 0
$failedList = New-Object System.Collections.Generic.List[string]

foreach ($archive in $archives) {
    $current++
    $pct = [math]::Round(($current / $total) * 100, 1)
    $label = "[$current/$total - $pct%] $($archive.Name)"

    if ($EXTRACT_IN_PLACE) {
        $destination = $archive.DirectoryName
    } else {
        # "Model.part1.rar" -> "Model_extracted" (not "Model.part1_extracted")
        $destination = Join-Path $archive.DirectoryName (($archive.BaseName -replace '\.part0*1$', '') + "_extracted")
        if ((Test-Path -LiteralPath $destination) -and @(Get-ChildItem -LiteralPath $destination -Force).Count -gt 0) {
            Write-Host "$label - already extracted, skipping" -ForegroundColor DarkGray
            $skipped++
            continue
        }
    }

    $parts = Get-ArchiveParts $archive
    Write-Host "$label - extracting..." -ForegroundColor Cyan
    $createdDest = $false
    $jobDir = $null
    try {
        if (-not (Test-Path -LiteralPath $destination)) {
            [void][System.IO.Directory]::CreateDirectory($destination)
            $createdDest = $true
        }

        if ($LOCAL_STAGING) {
            # Copy the archive (all parts) to local disk, extract there
            $jobDir = Join-Path $LOCAL_STAGING_PATH ([guid]::NewGuid().ToString('N'))
            $srcDir = Join-Path $jobDir 'archive'
            $outDir = Join-Path $jobDir 'out'
            [void][System.IO.Directory]::CreateDirectory($srcDir)
            [void][System.IO.Directory]::CreateDirectory($outDir)
            foreach ($p in $parts) {
                [System.IO.File]::Copy($p.FullName, (Join-Path $srcDir $p.Name), $true)
            }
            $extractFrom = Join-Path $srcDir $archive.Name
            $extractTo = $outDir
        } else {
            $extractFrom = $archive.FullName
            $extractTo = $destination
        }

        if ($use7z) {
            $output = & $SEVEN_ZIP x -y "-o$extractTo" -- $extractFrom 2>&1
            if ($LASTEXITCODE -ne 0) {
                $msg = ($output | Where-Object { $_ -match 'ERROR' } | Select-Object -First 3) -join ' '
                throw "7-Zip exit code $LASTEXITCODE. $msg"
            }
        } else {
            Expand-ZipLiteral $extractFrom $extractTo
        }

        if ($LOCAL_STAGING) {
            Write-Host "  moving files to destination (robocopy)..." -ForegroundColor DarkCyan
            Move-WithRobocopy $outDir $destination
        }

        Write-Host "  OK" -ForegroundColor Green
        $ok++

        if ($DELETE_AFTER_EXTRACT) {
            try {
                foreach ($p in $parts) { Remove-Item -LiteralPath $p.FullName -Force -ErrorAction Stop }
                Write-Host "  archive deleted" -ForegroundColor DarkGray
                $deleted++
            } catch {
                Write-Host "  WARNING: could not delete archive: $($_.Exception.Message)" -ForegroundColor Yellow
            }
        }
    } catch {
        Write-Host "  FAILED: $($_.Exception.Message)" -ForegroundColor Red
        $failed++
        $failedList.Add($archive.FullName)
        # Remove a partial extraction folder so the next run retries it
        if (-not $EXTRACT_IN_PLACE -and $createdDest -and (Test-Path -LiteralPath $destination)) {
            Remove-Item -LiteralPath $destination -Recurse -Force -ErrorAction SilentlyContinue
        }
    } finally {
        if ($jobDir -and (Test-Path -LiteralPath $jobDir)) {
            Remove-Item -LiteralPath $jobDir -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}

if ($LOCAL_STAGING -and (Test-Path -LiteralPath $LOCAL_STAGING_PATH) -and
    @(Get-ChildItem -LiteralPath $LOCAL_STAGING_PATH -Force).Count -eq 0) {
    Remove-Item -LiteralPath $LOCAL_STAGING_PATH -Force -ErrorAction SilentlyContinue
}

$failedFile = Join-Path $SCRIPT_DIR "failed_archives.txt"
Remove-Item -LiteralPath $failedFile -Force -ErrorAction SilentlyContinue
if ($failedList.Count -gt 0) { $failedList | Set-Content -LiteralPath $failedFile -Encoding UTF8 }

Write-Host ""
Write-Host "Summary" -ForegroundColor Cyan
Write-Host "-------" -ForegroundColor Cyan
Write-Host ("{0,-26}{1}" -f "Extracted:", $ok) -ForegroundColor Green
Write-Host ("{0,-26}{1}" -f "Already extracted:", $skipped) -ForegroundColor Gray
Write-Host ("{0,-26}{1}" -f "Archives deleted:", $deleted) -ForegroundColor Gray
Write-Host ("{0,-26}{1}" -f "Failed:", $failed) -ForegroundColor $(if ($failed) { 'Red' } else { 'Gray' })
if ($failed -gt 0) { Write-Host "Failed archives are listed in: $failedFile" -ForegroundColor Yellow }
