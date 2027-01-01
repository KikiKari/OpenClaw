<?php
// abstraction-provenance: {"artifact_sha256": "1fb935a6af0f097d2f57f19d365b72fd0121daa2baa321c9c555b9e2eb67a0fa", "source_sha256": "d98778a027f2c2941bd267f4559b018f2bc745d7899d716557a18afa79e609a4", "target_language": "php"}
// check_language_tools.py — portiert nach php
// Quelle: python, Manager: check_language_tools.py
// Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py
$cases = [
    "javascript" => [["node", "--check"], "console.log(1);\n"],
    "perl5" => [["perl", "-c"], "use strict;\nprint 1;\n"],
    "python" => [["python3", "-m", "py_compile"], "print(1)\n"],
    "shell" => [["bash", "-n"], "echo 1\n"],
    "perl6" => [["raku", "-c"], "say 1;\n"],
    "ruby" => [["ruby", "-c"], "puts 1\n"],
    "lua" => [["luac", "-p"], "print(1)\n"],
    "go" => [["gofmt", "-e"], "package main\nfunc main() {}\n"],
];

// Temporäres Verzeichnis erstellen und sicherstellen, dass es gelöscht wird
$tempDir = sys_get_temp_dir() . DIRECTORY_SEPARATOR . uniqid('langtest_');
mkdir($tempDir);

try {
    foreach ($cases as $name => [$command, $code]) {
        $filePath = $tempDir . DIRECTORY_SEPARATOR . $name;
        file_put_contents($filePath, $code);

        // Befehl ausführen
        $cmd = array_merge($command, [$filePath]);
        $output = [];
        $returnVar = 0;

        // Umgebungsvariablen setzen, ähnlich wie in Python (PYTHONDONTWRITEBYTECODE)
        $env = $_SERVER;
        $env['PYTHONDONTWRITEBYTECODE'] = '1';

        exec(implode(' ', $cmd), $output, $returnVar);

        $stderr = implode("\n", $output);

        if ($returnVar === 0) {
            echo $name . " ok\n";
        } else {
            $errorMsg = substr($stderr, 0, 200);
            echo $name . " FAILED: " . $errorMsg . "\n";
        }

        if ($returnVar !== 0) {
            exit(1);
        }
    }

    // PowerShell Test
    $psFilePath = $tempDir . DIRECTORY_SEPARATOR . "test.ps1";
    file_put_contents($psFilePath, "Write-Output 1\n");

    // PowerShell ausführen
    $psCommand = "pwsh -NoProfile -Command \"$null = [ScriptBlock]::Create((Get-Content -Raw '" . escapeshellarg($psFilePath) . "'))\"";
    $psOutput = [];
    $psReturnVar = 0;
    exec($psCommand, $psOutput, $psReturnVar);

    if ($psReturnVar === 0) {
        echo "powershell ok\n";
    } else {
        echo "powershell FAILED\n";
        exit(1);
    }

    // Tcl Test
    $tclCommand = "tclsh /dev/stdin";
    $tclInput = "if {![info complete {set x 1}]} {exit 1}\n";
    $tclOutput = [];
    $tclReturnVar = 0;

    // exec unterstützt stdin nicht direkt, wir nutzen proc_open für besseren Kontrolle
    $descriptorspec = array(
       0 => ["pipe", "r"],  // stdin
       1 => ["pipe", "w"],  // stdout
       2 => ["pipe", "w"]   // stderr
    );
    $process = proc_open($tclCommand, $descriptorspec, $pipes);

    if (is_resource($process)) {
        // stdin schreiben
        fwrite($pipes[0], $tclInput);
        fclose($pipes[0]);

        // stdout und stderr lesen
        $tclStdout = stream_get_contents($pipes[1]);
        fclose($pipes[1]);
        $tclStderr = stream_get_contents($pipes[2]);
        fclose($pipes[2]);

        // Prozess beenden und Status holen
        $returnCode = proc_close($process);

        if ($returnCode === 0) {
            echo "tcl ok\n";
        } else {
            echo "tcl FAILED\n";
            exit(1);
        }
    } else {
        echo "tcl FAILED: Could not start tclsh process\n";
        exit(1);
    }

} catch (Exception $e) {
    // Fehlerbehandlung, falls nötig
} finally {
    // Aufräumen
    if (is_dir($tempDir)) {
        array_map('unlink', glob("$tempDir/*"));
        rmdir($tempDir);
    }
}
?>
