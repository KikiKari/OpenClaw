#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "31d26f142e3f87b56f5c55320359f91b2a402c12360b58e618d8eb1485c2d5d8", "source_sha256": "d98778a027f2c2941bd267f4559b018f2bc745d7899d716557a18afa79e609a4", "target_language": "powershell"}
# check_language_tools.py — portiert nach powershell
# Quelle: python, Manager: check_language_tools.py
# Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

$ErrorActionPreference = 'Stop'

$Cases = @{
    "javascript" = @("node", "--check", "console.log(1);")
    "perl5" = @("perl", "-c", "use strict; print 1;")
    "python" = @("python3", "-m", "py_compile", "print(1)")
    "shell" = @("bash", "-n", "echo 1")
    "perl6" = @("raku", "-c", "say 1;")
    "ruby" = @("ruby", "-c", "puts 1")
    "lua" = @("luac", "-p", "print(1)")
    "go" = @("gofmt", "-e", "package main func main() {}")
}

$TempDir = [System.IO.Path]::GetTempPath() + [System.IO.Path]::GetRandomFileName()
try {
    New-Item -ItemType Directory -Force -Path $TempDir | Out-Null
    
    foreach ($Name in $Cases.Keys) {
        $Command, $Code = $Cases[$Name]
        $File = Join-Path $TempDir $Name
        
        Set-Content -Path $File -Value $Code -Encoding UTF8
        
        $Args = @($Command) + @($File)
        
        try {
            $Result = Invoke-Expression "Start-Process -FilePath `"$($Command[0])`" -ArgumentList `$($Args[1..$Args.Length]) -Wait -NoNewWindow -PassThru"
            # Note: Start-Process returns the process object. We need to check its exit code.
            # However, for languages like node/perl, we can't easily get the child's exit code via Start-Process without additional logic.
            # A more robust way in PowerShell 7 is using [System.Diagnostics.Process].
            
            $Process = New-Object System.Diagnostics.Process
            $Process.StartInfo.FileName = $Command[0]
            $Process.StartInfo.Arguments = $Args[1..$Args.Length]
            $Process.StartInfo.RedirectStandardError = $true
            $Process.StartInfo.UseShellExecute = $false
            
            $Process.Start() | Out-Null
            $Process.WaitForExit()
            
            if ($Process.ExitCode -eq 0) {
                Write-Output "$Name ok"
            } else {
                $StdErr = $Process.StandardError.ReadToEnd()
                Write-Output "$Name FAILED: $($StdErr.Substring(0, [Math]::Min(200, $StdErr.Length)))"
                throw "Exit code non-zero for $Name"
            }
        } catch {
            # Handle cases where the command itself might not be found or other startup errors
            Write-Output "$Name FAILED: $_"
            throw
        }
    }

    $PsFile = Join-Path $TempDir "test.ps1"
    Set-Content -Path $PsFile -Value "Write-Output 1`n" -Encoding UTF8
    
    try {
        $ScriptBlock = [System.Management.Automation.ScriptBlock]::Create((Get-Content -Raw $PsFile))
        $null = Invoke-Expression "$ScriptBlock"
        Write-Output "powershell ok"
    } catch {
        Write-Output "powershell FAILED"
        throw
    }

    try {
        # Simulate TCL check logic: if not complete, exit 1.
        # We pass the code to tclsh via stdin.
        $TclInput = "if {![info complete {set x 1}]} {exit 1}`n"
        
        $TclProcess = New-Object System.Diagnostics.Process
        $TclProcess.StartInfo.FileName = "tclsh"
        $TclProcess.StartInfo.RedirectStandardInput = $true
        $TclProcess.StartInfo.RedirectStandardError = $true
        $TclProcess.StartInfo.UseShellExecute = $false
        
        $TclProcess.Start() | Out-Null
        $TclProcess.StandardInput.WriteLine($TclInput)
        $TclProcess.StandardInput.Close()
        $TclProcess.WaitForExit()
        
        if ($TclProcess.ExitCode -eq 0) {
            Write-Output "tcl ok"
        } else {
            Write-Output "tcl FAILED"
            throw "TCL check failed"
        }
    } catch {
        Write-Output "tcl FAILED: $_"
        throw
    }

} finally {
    if (Test-Path $TempDir) {
        Remove-Item -Path $TempDir -Recurse -Force
    }
}
