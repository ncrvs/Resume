<#
.SYNOPSIS
    Резервное копирование каталогов в ZIP с контрольной суммой SHA-256 и ротацией архивов.
.DESCRIPTION
    Архивирует указанные папки в ZIP-файл с временной меткой, рассчитывает SHA-256 для контроля
    целостности, удаляет архивы старше -RetentionDays и ведёт журнал выполнения.
.EXAMPLE
    .\Backup-WithRotation.ps1 -SourcePaths "C:\Data\Docs","C:\Data\Configs" -DestinationDir "D:\Backups" -RetentionDays 14
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string[]]$SourcePaths,

    [Parameter(Mandatory = $true)]
    [string]$DestinationDir,

    [string]$BackupPrefix = "backup",

    [ValidateRange(1, 365)]
    [int]$RetentionDays = 7,

    [string]$LogFile = ""
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

if (-not (Test-Path -Path $DestinationDir)) {
    New-Item -ItemType Directory -Path $DestinationDir -Force | Out-Null
}

if ([string]::IsNullOrWhiteSpace($LogFile)) {
    $LogFile = Join-Path $DestinationDir "backup_rotation.log"
}

function Write-Log {
    param([string]$Message, [string]$Level = "INFO")
    $line = "[$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')] [$Level] $Message"
    Add-Content -Path $LogFile -Value $line -Encoding UTF8
    Write-Host $line
}

try {
    Write-Log "=== Начало резервного копирования (Prefix=$BackupPrefix, Retention=${RetentionDays}d) ==="

    $validPaths = @()
    foreach ($p in $SourcePaths) {
        if (Test-Path -Path $p) {
            $validPaths += $p
        }
        else {
            Write-Log "Путь не найден и будет пропущен: $p" "WARN"
        }
    }

    if ($validPaths.Count -eq 0) {
        throw "Ни один из указанных исходных путей не существует."
    }

    $timestamp = Get-Date -Format "yyyyMMdd_HHmmss"
    $zipFile   = Join-Path $DestinationDir "${BackupPrefix}_${timestamp}.zip"
    $hashFile  = "${zipFile}.sha256"

    Write-Log "Архивирование $($validPaths.Count) путей в $zipFile..."
    Compress-Archive -Path $validPaths -DestinationPath $zipFile -CompressionLevel Optimal -Force

    if (-not (Test-Path -Path $zipFile)) {
        throw "ZIP-архив не был создан."
    }

    $fileInfo = Get-Item -Path $zipFile
    $sizeMB   = [Math]::Round($fileInfo.Length / 1MB, 2)
    $sha256   = (Get-FileHash -Path $zipFile -Algorithm SHA256).Hash
    "$sha256  $($fileInfo.Name)" | Set-Content -Path $hashFile -Encoding ASCII

    Write-Log "Архив создан успешно: $($fileInfo.Name) ($sizeMB MB), SHA256=$sha256"

    # Ротация архивов и файлов контрольных сумм старше RetentionDays
    $cutoffDate = (Get-Date).AddDays(-$RetentionDays)
    $expired = Get-ChildItem -Path $DestinationDir -File | Where-Object {
        ($_.Name -like "${BackupPrefix}_*.zip" -or $_.Name -like "${BackupPrefix}_*.sha256") -and
        $_.LastWriteTime -lt $cutoffDate
    }

    $removedCount = 0
    foreach ($old in $expired) {
        Remove-Item -Path $old.FullName -Force
        Write-Log "Ротация: удалён старый файл $($old.Name) (от $($old.LastWriteTime.ToString('yyyy-MM-dd')))"
        $removedCount++
    }

    Write-Log "=== Резервное копирование завершено. Удалено устаревших файлов: $removedCount ==="
}
catch {
    Write-Log "Ошибка резервного копирования: $($_.Exception.Message)" "ERROR"
    exit 1
}
