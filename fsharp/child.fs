// abstraction-provenance: {"artifact_sha256": "420a455f9103496fe13b244fe98284f205a7fda8ddddca16118ffbcf00a0ec86", "source_sha256": "b8fa852757ea26959778992a4985b2fc0a35da72b550692b444ccd669260f014", "target_language": "fsharp"}
// child.js — portiert nach fsharp
// Quelle: javascript, Manager: child.js
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

open System
open System.Diagnostics
open System.IO

let keepAlive = System.Threading.Timer.Create (fun _ -> () ) 1000. true
let shutdown = fun () ->
    keepAlive.Dispose()
    Environment.Exit 0

[<EntryPoint>]
let main argv =
    use writer = new StreamWriter(Console.OpenStandardOutput())
    do writer.WriteLine "ready"
    ignore (Console.CancelKeyPress.Added (fun _ _ -> shutdown()))
    ignore (System.AppDomain.CurrentDomain.ProcessExit.Added shutdown)
    0
