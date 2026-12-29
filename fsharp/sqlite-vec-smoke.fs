// abstraction-provenance: {"artifact_sha256": "e0cc791175329267bb90d5934d3e926943ad24c4d894b24c9d6b92a4b01802d6", "source_sha256": "8ec3d801d0245c44e6cd926baa89388c6e541d4fa4c4caa70ff0c0c94f6369d9", "target_language": "fsharp"}
// sqlite-vec-smoke.mjs — portiert nach fsharp
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/sqlite-vec-smoke.mjs
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

open System
open System.Globalization
open System.IO
open System.Runtime.InteropServices
open System.Text

module NativeSqlite =
    [<DllImport("sqlite3", CallingConvention = CallingConvention.Cdecl, EntryPoint = "sqlite3_open")>]
    extern int sqlite3_open([<MarshalAs(UnmanagedType.LPUTF8Str)>] string filename, nativeint& db)

    [<DllImport("sqlite3", CallingConvention = CallingConvention.Cdecl, EntryPoint = "sqlite3_close")>]
    extern int sqlite3_close(nativeint db)

    [<DllImport("sqlite3", CallingConvention = CallingConvention.Cdecl, EntryPoint = "sqlite3_errmsg")>]
    extern nativeint sqlite3_errmsg(nativeint db)

    [<DllImport("sqlite3", CallingConvention = CallingConvention.Cdecl, EntryPoint = "sqlite3_exec")>]
    extern int sqlite3_exec(
        nativeint db,
        [<MarshalAs(UnmanagedType.LPUTF8Str)>] string sql,
        nativeint callback,
        nativeint argument,
        nativeint& errorMessage
    )

    [<DllImport("sqlite3", CallingConvention = CallingConvention.Cdecl, EntryPoint = "sqlite3_prepare_v2")>]
    extern int sqlite3_prepare_v2(
        nativeint db,
        [<MarshalAs(UnmanagedType.LPUTF8Str)>] string sql,
        int byteCount,
        nativeint& statement,
        nativeint& tail
    )

    [<DllImport("sqlite3", CallingConvention = CallingConvention.Cdecl, EntryPoint = "sqlite3_step")>]
    extern int sqlite3_step(nativeint statement)

    [<DllImport("sqlite3", CallingConvention = CallingConvention.Cdecl, EntryPoint = "sqlite3_finalize")>]
    extern int sqlite3_finalize(nativeint statement)

    [<DllImport("sqlite3", CallingConvention = CallingConvention.Cdecl, EntryPoint = "sqlite3_bind_text")>]
    extern int sqlite3_bind_text(
        nativeint statement,
        int index,
        [<MarshalAs(UnmanagedType.LPUTF8Str)>] string value,
        int byteCount,
        nativeint destructor
    )

    [<DllImport("sqlite3", CallingConvention = CallingConvention.Cdecl, EntryPoint = "sqlite3_bind_blob")>]
    extern int sqlite3_bind_blob(nativeint statement, int index, byte[] value, int byteCount, nativeint destructor)

    [<DllImport("sqlite3", CallingConvention = CallingConvention.Cdecl, EntryPoint = "sqlite3_column_text")>]
    extern nativeint sqlite3_column_text(nativeint statement, int column)

    [<DllImport("sqlite3", CallingConvention = CallingConvention.Cdecl, EntryPoint = "sqlite3_column_double")>]
    extern double sqlite3_column_double(nativeint statement, int column)

    [<DllImport("sqlite3", CallingConvention = CallingConvention.Cdecl, EntryPoint = "sqlite3_enable_load_extension")>]
    extern int sqlite3_enable_load_extension(nativeint db, int enabled)

    [<DllImport("sqlite3", CallingConvention = CallingConvention.Cdecl, EntryPoint = "sqlite3_load_extension")>]
    extern int sqlite3_load_extension(
        nativeint db,
        [<MarshalAs(UnmanagedType.LPUTF8Str)>] string path,
        nativeint entryPoint,
        nativeint& errorMessage
    )

    [<DllImport("sqlite3", CallingConvention = CallingConvention.Cdecl, EntryPoint = "sqlite3_free")>]
    extern void sqlite3_free(nativeint pointer)

let readNativeString (pointer: nativeint) =
    if pointer = 0n then "" else Marshal.PtrToStringUTF8(pointer)

let checkResult db operation result =
    if result <> 0 then
        let message = readNativeString (NativeSqlite.sqlite3_errmsg db)
        failwith (sprintf "%s: %s" operation message)

let getExtensionPath () =
    let fileNames =
        [ "vec0.dll"; "vec0.dylib"; "vec0.so"
          "sqlite-vec.dll"; "sqlite-vec.dylib"; "sqlite-vec.so"
          "sqlite_vec.dll"; "sqlite_vec.dylib"; "sqlite_vec.so"
          "libvec0.dylib"; "libvec0.so"; "vec0.node" ]

    let candidates = ResizeArray<string>()

    match Environment.GetEnvironmentVariable("SQLITE_VEC_EXTENSION") with
    | null
    | "" -> ()
    | path -> candidates.Add(path)

    let mutable directory = DirectoryInfo(Environment.CurrentDirectory)
    while not (isNull directory) do
        for name in fileNames do
            candidates.Add(Path.Combine(directory.FullName, name))
            candidates.Add(Path.Combine(directory.FullName, "node_modules", "sqlite-vec", name))
            candidates.Add(Path.Combine(directory.FullName, "node_modules", "sqlite-vec", "dist", name))
        directory <- directory.Parent

    for name in fileNames do
        candidates.Add(Path.Combine(AppContext.BaseDirectory, name))
        candidates.Add(Path.Combine(AppContext.BaseDirectory, "node_modules", "sqlite-vec", name))
        candidates.Add(Path.Combine(AppContext.BaseDirectory, "node_modules", "sqlite-vec", "dist", name))

    match candidates |> Seq.tryFind File.Exists with
    | Some path -> Path.GetFullPath(path)
    | None ->
        let preferred =
            if OperatingSystem.IsWindows() then "vec0.dll"
            elif OperatingSystem.IsMacOS() then "vec0.dylib"
            else "vec0.so"
        Path.GetFullPath(Path.Combine(Environment.CurrentDirectory, "node_modules", "sqlite-vec", preferred))

let vec (values: float32 array) =
    let bytes = Array.zeroCreate<byte> (values.Length * sizeof<float32>)
    for index in 0 .. values.Length - 1 do
        let valueBytes = BitConverter.GetBytes(values[index])
        Buffer.BlockCopy(valueBytes, 0, bytes, index * sizeof<float32>, sizeof<float32>)
    bytes

let dbPath = ":memory:"
let mutable db = 0n
checkResult 0n "sqlite3_open" (NativeSqlite.sqlite3_open(dbPath, &db))

let extensionPath = getExtensionPath ()

try
    checkResult db "sqlite3_enable_load_extension" (NativeSqlite.sqlite3_enable_load_extension(db, 1))
    let mutable loadError = 0n
    let loadResult = NativeSqlite.sqlite3_load_extension(db, extensionPath, 0n, &loadError)

    if loadResult <> 0 then
        let message =
            if loadError <> 0n then
                let text = readNativeString loadError
                NativeSqlite.sqlite3_free(loadError)
                text
            else
                readNativeString (NativeSqlite.sqlite3_errmsg db)
        failwith message
with error ->
    Console.Error.WriteLine("sqlite-vec load failed:")
    Console.Error.WriteLine(error.Message)
    Console.Error.WriteLine("expected extension path: " + extensionPath)
    NativeSqlite.sqlite3_close(db) |> ignore
    Environment.Exit(1)

let execute sql =
    let mutable errorMessage = 0n
    let result = NativeSqlite.sqlite3_exec(db, sql, 0n, 0n, &errorMessage)
    if result <> 0 then
        let message =
            if errorMessage <> 0n then
                let text = readNativeString errorMessage
                NativeSqlite.sqlite3_free(errorMessage)
                text
            else
                readNativeString (NativeSqlite.sqlite3_errmsg db)
        failwith message

let prepare sql =
    let mutable statement = 0n
    let mutable tail = 0n
    checkResult db "sqlite3_prepare_v2" (NativeSqlite.sqlite3_prepare_v2(db, sql, -1, &statement, &tail))
    statement

let transient = nativeint -1

let insertOne statement id values =
    checkResult db "sqlite3_bind_text" (NativeSqlite.sqlite3_bind_text(statement, 1, id, -1, transient))
    let embedding = vec values
    checkResult db "sqlite3_bind_blob" (NativeSqlite.sqlite3_bind_blob(statement, 2, embedding, embedding.Length, transient))
    let result = NativeSqlite.sqlite3_step(statement)
    if result <> 101 then checkResult db "sqlite3_step" result
    NativeSqlite.sqlite3_finalize(statement) |> ignore

execute """
  CREATE VIRTUAL TABLE v USING vec0(
    id TEXT PRIMARY KEY,
    embedding FLOAT[4]
  );
"""

let insert = prepare "INSERT INTO v (id, embedding) VALUES (?, ?)"
insertOne insert "a" [| 1.0f; 0.0f; 0.0f; 0.0f |]

let insert = prepare "INSERT INTO v (id, embedding) VALUES (?, ?)"
insertOne insert "b" [| 0.0f; 1.0f; 0.0f; 0.0f |]

let insert = prepare "INSERT INTO v (id, embedding) VALUES (?, ?)"
insertOne insert "c" [| 0.2f; 0.2f; 0.0f; 0.0f |]

let query = prepare "SELECT id, vec_distance_cosine(embedding, ?) AS dist FROM v ORDER BY dist ASC"
let queryVector = vec [| 1.0f; 0.0f; 0.0f; 0.0f |]
checkResult db "sqlite3_bind_blob" (NativeSqlite.sqlite3_bind_blob(query, 1, queryVector, queryVector.Length, transient))

let rows = ResizeArray<string * double>()
let mutable stepResult = NativeSqlite.sqlite3_step(query)

while stepResult = 100 do
    let id = readNativeString (NativeSqlite.sqlite3_column_text(query, 0))
    let distance = NativeSqlite.sqlite3_column_double(query, 1)
    rows.Add(id, distance)
    stepResult <- NativeSqlite.sqlite3_step(query)

if stepResult <> 101 then checkResult db "sqlite3_step" stepResult
NativeSqlite.sqlite3_finalize(query) |> ignore

Console.WriteLine("sqlite-vec ok")
let formattedRows =
    rows
    |> Seq.map (fun (id, distance) ->
        let escapedId = id.Replace("\\", "\\\\").Replace("'", "\\'")
        let formattedDistance = distance.ToString("G", CultureInfo.InvariantCulture)
        sprintf "{ id: '%s', dist: %s }" escapedId formattedDistance)
    |> String.concat ", "
Console.WriteLine("[" + formattedRows + "]")

NativeSqlite.sqlite3_close(db) |> ignore
