<?php
// abstraction-provenance: {"artifact_sha256": "3b0e115c2b1c9f91c59551ab0bf3c02dbe7f3a318c8022172ced648c275ff783", "source_sha256": "38390e5c16266050829f3193f79ca05d8ec898095dc834f407431d87ecfadeb8", "target_language": "php"}
// server-maintenance.sh — portiert nach php
// Quelle: shell, OpenClaw@gateway1:scripts/server-maintenance.sh
// auch in: OpenClaw@gateway2:scripts/server-maintenance.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py
// Server Maintenance Script
// RAM: 8GB, Uhr: Europe/Berlin

define('LOG_FILE', '/var/log/server-maintenance.log');
define('RAM_TOTAL_MB', 8192); // 8GB in MB

date_default_timezone_set('Europe/Berlin');

$DATE = date('Y-m-d H:i:s');
$HOST = gethostname();

// Farben für Terminal (ANSI)
$RED = "\033[0;31m";
$GREEN = "\033[0;32m";
$YELLOW = "\033[1;33m";
$NC = "\033[0m";

$logMessage = "[$DATE] === Server Maintenance Check ===\n";
echo $logMessage;
file_put_contents(LOG_FILE, $logMessage, FILE_APPEND);

// 1. APT Update Check
$logMessage = "[$DATE] Checking for updates...\n";
echo $logMessage;
file_put_contents(LOG_FILE, $logMessage, FILE_APPEND);

$aptUpdateOutput = shell_exec('apt update -qq 2>&1');
$aptUpdateLines = array_slice(array_filter(explode("\n", $aptUpdateOutput)), -5);
foreach ($aptUpdateLines as $line) {
    $line = trim($line);
    $output = "[$DATE] $line\n";
    echo $output;
    file_put_contents(LOG_FILE, $output, FILE_APPEND);
}

$updates = (int) trim(shell_exec("apt list --upgradable 2>/dev/null | wc -l"));
if ($updates > 1) {
    $warning = "[$DATE] ⚠️ $updates packages can be upgraded\n";
    echo $warning;
    file_put_contents(LOG_FILE, $warning, FILE_APPEND);
}

// 2. RAM Check
$logMessage = "[$DATE] Checking RAM usage...\n";
echo $logMessage;
file_put_contents(LOG_FILE, $logMessage, FILE_APPEND);

$freeOutput = shell_exec('free -m');
$freeLines = explode("\n", $freeOutput);
$memLine = null;
foreach ($freeLines as $line) {
    if (preg_match('/^Mem:/', $line)) {
        $memLine = preg_split('/\s+/', trim($line));
        break;
    }
}
if ($memLine && count($memLine) >= 4) {
    $ramUsed = (int) $memLine[2];
    $ramPercent = (int) (($ramUsed * 100) / RAM_TOTAL_MB);
    $ramMessage = "[$DATE] RAM: {$ramUsed}MB / " . RAM_TOTAL_MB . "MB ({$ramPercent}%)\n";
    echo $ramMessage;
    file_put_contents(LOG_FILE, $ramMessage, FILE_APPEND);

    if ($ramPercent > 90) {
        $alert = "[$DATE] 🔴 WARNING: RAM usage > 90%!\n";
        echo $alert;
        file_put_contents(LOG_FILE, $alert, FILE_APPEND);
    } elseif ($ramPercent > 80) {
        $alert = "[$DATE] 🟡 WARNING: RAM usage > 80%\n";
        echo $alert;
        file_put_contents(LOG_FILE, $alert, FILE_APPEND);
    }
}

// 3. Disk Space Check
$logMessage = "[$DATE] Checking disk space...\n";
echo $logMessage;
file_put_contents(LOG_FILE, $logMessage, FILE_APPEND);

$dfOutput = shell_exec('df -h /');
$dfLines = array_filter(explode("\n", $dfOutput));
$lastLine = trim(end($dfLines));
$dfParts = preg_split('/\s+/', $lastLine);
if (count($dfParts) >= 5) {
    $usedSpace = $dfParts[2];
    $totalSpace = $dfParts[1];
    $diskPercentStr = str_replace('%', '', $dfParts[4]);
    $diskPercent = (int) $diskPercentStr;
    $diskMessage = "Disk: {$usedSpace} / {$totalSpace} ({$dfParts[4]} used)\n";
    echo "[$DATE] $diskMessage";
    file_put_contents(LOG_FILE, "[$DATE] $diskMessage", FILE_APPEND);

    if ($diskPercent > 90) {
        $alert = "[$DATE] 🔴 WARNING: Disk > 90%!\n";
        echo $alert;
        file_put_contents(LOG_FILE, $alert, FILE_APPEND);
    } elseif ($diskPercent > 80) {
        $alert = "[$DATE] 🟡 WARNING: Disk > 80%\n";
        echo $alert;
        file_put_contents(LOG_FILE, $alert, FILE_APPEND);
    }
}

// 4. NTP Check
$logMessage = "[$DATE] Checking NTP sync...\n";
echo $logMessage;
file_put_contents(LOG_FILE, $logMessage, FILE_APPEND);

$timedatectl = shell_exec('timedatectl status');
if (strpos($timedatectl, 'NTP synchronized: yes') !== false) {
    $ntpStatus = "[$DATE] ✅ NTP synchronized\n";
} else {
    $ntpStatus = "[$DATE] ⚠️ NTP not synchronized\n";
}
echo $ntpStatus;
file_put_contents(LOG_FILE, $ntpStatus, FILE_APPEND);

// 5. OpenClaw Gateway Status
$logMessage = "[$DATE] Checking OpenClaw Gateway...\n";
echo $logMessage;
file_put_contents(LOG_FILE, $logMessage, FILE_APPEND);

$serviceStatus = shell_exec('systemctl is-active openclaw-gateway');
if (trim($serviceStatus) === 'active') {
    $gatewayStatus = "[$DATE] ✅ OpenClaw Gateway running\n";
} else {
    $gatewayStatus = "[$DATE] 🔴 OpenClaw Gateway NOT running!\n";
    shell_exec('systemctl restart openclaw-gateway');
}
echo $gatewayStatus;
file_put_contents(LOG_FILE, $gatewayStatus, FILE_APPEND);

// 6. Load Average
$uptime = shell_exec('uptime');
$load = '';
if (preg_match('/load average.*?(\d+\.\d+)/', $uptime, $matches)) {
    $load = $matches[1];
} else {
    $load = 'unknown';
}
$loadMessage = "[$DATE] Load Average: $load\n";
echo $loadMessage;
file_put_contents(LOG_FILE, $loadMessage, FILE_APPEND);

// Abschluss
$endMessage = "[$DATE] === Maintenance Complete ===\n\n";
echo $endMessage;
file_put_contents(LOG_FILE, $endMessage, FILE_APPEND);
?>
