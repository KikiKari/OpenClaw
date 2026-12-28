// abstraction-provenance: {"artifact_sha256": "acf5a1948a48efd470b78a4aa72ff589dd108789ad211e2ededa413f45fe0183", "source_sha256": "994170e8e95ae7e8bd7564512b31b67821e81c5b77b3b9fd41bad3d0fc2ee46c", "target_language": "fsharp"}
// ios-pull-gateway-log.sh — portiert nach fsharp
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/dev/ios-pull-gateway-log.sh
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

open System
open System.IO
open System.Diagnostics
open System.Collections.Generic

let allArgs = Environment.GetCommandLineArgs()
let cliArgs =
    if allArgs.Length > 1 then allArgs.[1..] else [||]

let argOr index defaultValue =
    if cliArgs.Length > index && not (String.IsNullOrEmpty(cliArgs.[index])) then
        cliArgs.[index]
    else
        defaultValue

let deviceUdid = argOr 0 "00008130-000630CE0146001C"
let bundleId = argOr 1 "ai.openclaw.ios.dev.mariano.test"
let dest = argOr 2 "/tmp/openclaw-gateway.log"

let psi = ProcessStartInfo()
psi.FileName <- "xcrun"
psi.UseShellExecute <- false
psi.RedirectStandardOutput <- true
psi.ArgumentList.Add("devicectl")
psi.ArgumentList.Add("device")
psi.ArgumentList.Add("copy")
psi.ArgumentList.Add("from")
psi.ArgumentList.Add("--device")
psi.ArgumentList.Add(deviceUdid)
psi.ArgumentList.Add("--domain-type")
psi.ArgumentList.Add("appDataContainer")
psi.ArgumentList.Add("--domain-identifier")
psi.ArgumentList.Add(bundleId)
psi.ArgumentList.Add("--source")
psi.ArgumentList.Add("Documents/openclaw-gateway.log")
psi.ArgumentList.Add("--destination")
psi.ArgumentList.Add(dest)

use proc = Process.Start(psi)
proc.StandardOutput.ReadToEnd() |> ignore
proc.WaitForExit()

if proc.ExitCode <> 0 then
    exit proc.ExitCode

printfn "Pulled to: %s" dest

let printLastLines (path: string) (count: int) =
    use reader = new StreamReader(path)
    let buffer = Queue<string>(count)
    let mutable line = reader.ReadLine()
    while not (isNull line) do
        if buffer.Count = count then
            buffer.Dequeue() |> ignore
        buffer.Enqueue(line)
        line <- reader.ReadLine()
    for l in buffer do
        Console.WriteLine(l)

printLastLines dest 200
