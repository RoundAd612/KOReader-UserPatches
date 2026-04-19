$ErrorActionPreference = 'Stop'

# Load required .NET assemblies
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem

# ---------- CONFIGURATION ----------
$TargetSite = "oceanofpdf.com"
$RegexPattern = "(?is)<div\b[^>]*>.*?$($TargetSite).*?<\/div>\s*(?=<\/body>)"
$TextExtensions = @(".xhtml", ".html", ".htm", ".xml", ".opf")
$KOReaderPath = "C:\Users\ajtba\Documents\_Backed Up Files\KOReaderBooks"

# ---------- MENU SYSTEM ----------
Clear-Host
Write-Host "==============================================" -ForegroundColor Cyan
Write-Host "       EPUB WATERMARK REMOVER v3.2" -ForegroundColor Cyan
Write-Host "==============================================" -ForegroundColor Cyan
Write-Host "1) KOReader Books (Clean Watermarks)"
Write-Host "2) Downloads (Clean Watermarks)"
Write-Host "3) Different Location (Manual Path)"
Write-Host "4) Exit"
Write-Host "5) DELETE ALL BACKUPS (.original.epub) in KOReader" -ForegroundColor Red
Write-Host "----------------------------------------------"

$Choice = Read-Host "Select an option [1-5]"
$TargetFolder = ""

# ---------- MENU LOGIC ----------
switch ($Choice) {
    "1" { $TargetFolder = $KOReaderPath }
    "2" { $TargetFolder = "C:\Users\ajtba\Downloads" }
    "3" { 
        $TargetFolder = Read-Host "Paste the full folder path"
        $TargetFolder = $TargetFolder.Trim('"').Trim("'")
    }
    "4" { Write-Host "Exiting..."; exit }
    "5" {
        # Special Maintenance Mode: Delete Backups
        $Backups = Get-ChildItem -LiteralPath $KOReaderPath -Filter *.original.epub -File
        if ($Backups.Count -eq 0) {
            Write-Host "[-] No backup files found to delete." -ForegroundColor Yellow
        } else {
            Write-Host "[!] Found $($Backups.Count) backup files." -ForegroundColor Yellow
            $Confirm = Read-Host "Are you sure you want to delete these? (Y/N)"
            if ($Confirm -eq 'Y' -or $Confirm -eq 'y') {
                $Backups | Remove-Item -Force
                Write-Host "[+] Successfully deleted $($Backups.Count) files." -ForegroundColor Green
            } else {
                Write-Host "[-] Operation cancelled."
            }
        }
        Pause
        exit
    }
    Default { Write-Host "Invalid selection. Exiting..."; exit }
}

# Validate the folder exists for cleaning options
if (-not (Test-Path -LiteralPath $TargetFolder)) {
    Write-Host "[!] Error: Folder not found: $TargetFolder" -ForegroundColor Red
    Pause
    exit
}

# ---------- HELPER FUNCTIONS ----------

function Test-IsTextFile {
    param([string]$FileName)
    $ext = [System.IO.Path]::GetExtension($FileName).ToLowerInvariant()
    return $TextExtensions -contains $ext
}

# ---------- MAIN EXECUTION (Cleaning) ----------

$EpubFiles = Get-ChildItem -LiteralPath $TargetFolder -Filter *.epub -File | Where-Object { $_.Name -notlike "*.original.epub" }

if ($EpubFiles.Count -eq 0) {
    Write-Host "[-] No EPUB files found in: $TargetFolder" -ForegroundColor Yellow
    Pause
    exit
}

$GlobalChangeList = @()
$TotalRemovals = 0

Write-Host "`nProcessing files in: $TargetFolder" -ForegroundColor Green

for ($i = 0; $i -lt $EpubFiles.Count; $i++) {
    $CurrentFile = $EpubFiles[$i]
    $FilesModifiedInBook = 0
    
    Write-Progress -Activity "Cleaning EPUBs" -Status "Processing: $($CurrentFile.Name)" -PercentComplete (($i / $EpubFiles.Count) * 100)

    try {
        $BackupPath = $CurrentFile.FullName -replace "\.epub$", ".original.epub"
        if (-not (Test-Path -LiteralPath $BackupPath)) {
            Copy-Item -LiteralPath $CurrentFile.FullName -Destination $BackupPath -Force
        }

        $Zip = [System.IO.Compression.ZipFile]::Open($CurrentFile.FullName, [System.IO.Compression.ZipArchiveMode]::Update)
        $Entries = $Zip.Entries | Where-Object { Test-IsTextFile $_.FullName }

        foreach ($Entry in $Entries) {
            $Reader = New-Object System.IO.StreamReader($Entry.Open())
            $Content = $Reader.ReadToEnd()
            $Reader.Dispose()

            if ($Content -match $RegexPattern) {
                $NewContent = [regex]::Replace($Content, $RegexPattern, "")
                
                $Stream = $Entry.Open()
                $Stream.SetLength(0) 
                $Writer = New-Object System.IO.StreamWriter($Stream, (New-Object System.Text.UTF8Encoding($false)))
                $Writer.Write($NewContent)
                $Writer.Flush()
                $Writer.Dispose()
                $Stream.Dispose()

                $FilesModifiedInBook++
                $TotalRemovals++
            }
        }
        $Zip.Dispose()

        if ($FilesModifiedInBook -gt 0) {
            $GlobalChangeList += $CurrentFile.Name
            Write-Host "[+] Modified: $($CurrentFile.Name) ($FilesModifiedInBook sections)" -ForegroundColor Cyan
        } else {
            Write-Host "[.] Clean:    $($CurrentFile.Name)" -ForegroundColor Gray
            if (Test-Path -LiteralPath $BackupPath) { Remove-Item -LiteralPath $BackupPath }
        }
    }
    catch {
        Write-Host "[!] Error processing $($CurrentFile.Name): $($_.Exception.Message)" -ForegroundColor Red
        if ($null -ne $Zip) { $Zip.Dispose() }
    }
}

# ---------- FINAL SUMMARY ----------

Write-Host "`n" + ("=" * 45)
Write-Host "             CLEANUP COMPLETE"
Write-Host ("=" * 45)
Write-Host "Target Folder:        $TargetFolder"
Write-Host "Total Books Scanned:  $($EpubFiles.Count)"
Write-Host "Total Books Modified: $($GlobalChangeList.Count)"
Write-Host "Total Removals:       $TotalRemovals"

if ($GlobalChangeList.Count -gt 0) {
    Write-Host "`nModified Books List:" -ForegroundColor Cyan
    $GlobalChangeList | ForEach-Object { Write-Host " - $_" }
}

Write-Progress -Activity "Cleaning EPUBs" -Completed
Write-Host "`n"
Pause