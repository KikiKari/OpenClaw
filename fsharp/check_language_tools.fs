// abstraction-provenance: {"artifact_sha256": "acb022874e503a2615b2c833b062f37f262729577d1a33f3a04fbccf8cbe68de", "source_sha256": "d98778a027f2c2941bd267f4559b018f2bc745d7899d716557a18afa79e609a4", "target_language": "fsharp"}
// check_language_tools.py — portiert nach fsharp
// Quelle: python, Manager: check_language_tools.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

open System
open System.IO
open System.Diagnostics
open System.Text

let cases = 
    [ ("javascript", ["node", "--check"], "console.log(1);\n")
    ; ("perl5", ["perl", "-c"], "use strict;\nprint 1;\n")
    ; ("python", ["python3", "-m", "py_compile"], "print(1)\n")
    ; ("shell", ["bash", "-n"], "echo 1\n")
    ; ("perl6", ["raku", "-c"], "say 1;\n")
    ; ("ruby", ["ruby", "-c"], "puts 1\n")
    ; ("lua", ["luac", "-p"], "print(1)\n")
    ; ("go", ["gofmt", "-e"], "package main\nfunc main() {}\n")
    ]

let runCheck (name: string) (command: string list) (code: string) =
    let tempDir = System.IO.Path.GetTempPath() |> System.IO.Directory.CreateDirectory
    let filePath = System.IO.Path.Combine(tempDir, name)
    use writer = new StreamWriter(filePath)
    writer.Write(code)
    writer.Flush()

    let envVars = Environment.GetEnvironmentVariables() :> IDictionary<string, string>
    let envDict = 
        [ for kvp in envVars do yield (kvp.Key, kvp.Value) ]
        |> List.toArray
        |> dict
    
    let processInfo = new ProcessStartInfo(command[0], command[1..])
    processInfo.Arguments <- String.Join(" ", command[1..])
    processInfo.CreateNoWindow <- true
    processInfo.UseShellExecute <- false
    processInfo.RedirectStandardError <- true
    processInfo.StandardErrorEncoding <- Encoding.UTF8
    
    // Set PYTHONDONTWRITEBYTECODE for Python specifically if needed, though handled by env dict generally
    let pythonEnv = 
        match name with
        | "python" -> dict.Add("PYTHONDONTWRITEBYTECODE", "1") |> dict
        | _ -> dict

    let finalEnv = 
        [ for kvp in envDict do yield (kvp.Key, kvp.Value) ]
        @ [ ("PYTHONPATH", "") ] // Ensure clean path if necessary, though not strictly required by original logic
        |> List.toArray
        |> dict
    
    processInfo.Environment <- finalEnv

    let process = new Process()
    process.StartInfo <- processInfo
    process.Start() |> ignore
    process.WaitForExit()
    
    let exitCode = process.ExitCode
    let stderr = process.StandardError.ReadToEnd()
    process.Dispose()

    if exitCode <> 0 then
        sprintf "%s FAILED: %s" name (if String.IsNullOrEmpty(stderr) then "" else stderr.Substring(0, System.Math.Min(200, stderr.Length)))
    else
        sprintf "%s ok" name

let runPowerShellCheck () =
    let tempDir = System.IO.Path.GetTempPath() |> System.IO.Directory.CreateDirectory
    let filePath = System.IO.Path.Combine(tempDir, "test.ps1")
    use writer = new StreamWriter(filePath)
    writer.Write("Write-Output 1\n")
    writer.Flush()

    let processInfo = new ProcessStartInfo("pwsh", "-NoProfile", "-Command", $"$null = [ScriptBlock]::Create((Get-Content -Raw '{filePath}'))")
    processInfo.CreateNoWindow <- true
    processInfo.UseShellExecute <- false
    processInfo.RedirectStandardError <- true
    processInfo.StandardErrorEncoding <- Encoding.UTF8

    let process = new Process()
    process.StartInfo <- processInfo
    process.Start() |> ignore
    process.WaitForExit()
    
    let exitCode = process.ExitCode
    process.Dispose()

    if exitCode <> 0 then
        sprintf "powershell FAILED"
    else
        sprintf "powershell ok"

let runTclCheck () =
    let input = "if {![info complete {set x 1}]} {exit 1}\n"
    let processInfo = new ProcessStartInfo("tclsh", "/dev/stdin")
    processInfo.CreateNoWindow <- true
    processInfo.UseShellExecute <- false
    processInfo.RedirectStandardInput <- true
    processInfo.RedirectStandardError <- true
    processInfo.StandardErrorEncoding <- Encoding.UTF8
    processInfo.StandardInputEncoding <- Encoding.UTF8

    let process = new Process()
    process.StartInfo <- processInfo
    process.Start() |> ignore
    
    use writer = process.StandardInput.GetStream()
    writer.Write(input)
    writer.Flush()
    
    process.WaitForExit()
    
    let exitCode = process.ExitCode
    process.Dispose()

    if exitCode <> 0 then
        sprintf "tcl FAILED"
    else
        sprintf "tcl ok"

[ for (name, command, code) in cases do 
    yield runCheck name command code ]
|> List.toArray
|> Array.fold (fun acc result -> 
    match result with
    | s when String.contains "FAILED" s -> raise (System.Exception(s))
    | _ -> ()
) ()

runPowerShellCheck () |> ignore
runTclCheck () |> ignore
