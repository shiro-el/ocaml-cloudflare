(** CLI entrypoint for generating OCaml Cloudflare SDK modules from OpenAPI 3.
*)

let write_file path content =
  let oc = open_out_bin path in
  Fun.protect
    ~finally:(fun () -> close_out_noerr oc)
    (fun () -> output_string oc content)

let () =
  let spec = ref "" in
  let prefix = ref "" in
  let module_name = ref "" in
  let out_dir = ref "." in
  let max_paths = ref (-1) in
  let specs =
    [
      ("--spec", Arg.Set_string spec, "Path to Cloudflare OpenAPI 3 JSON file");
      ( "--prefix",
        Arg.Set_string prefix,
        "Path prefix to include (e.g. /accounts/{account_id}/pages/projects)" );
      ( "--module",
        Arg.Set_string module_name,
        "Output OCaml module base name (lowercase, e.g. pages)" );
      ("--out-dir", Arg.Set_string out_dir, "Output directory for .ml/.mli");
      ( "--max-paths",
        Arg.Set_int max_paths,
        "Optional maximum number of matching paths to emit" );
    ]
  in
  Arg.parse specs
    (fun _ -> ())
    "cf_codegen --spec FILE --prefix PREFIX --module NAME [--out-dir DIR]";
  if !spec = "" || !prefix = "" || !module_name = "" then (
    prerr_endline
      "Usage: cf_codegen --spec FILE --prefix PREFIX --module NAME [--out-dir \
       DIR] [--max-paths N]";
    exit 2);
  match Openapi.load_file !spec with
  | Error msg ->
      Printf.eprintf "Failed to parse OpenAPI spec %s: %s\n" !spec msg;
      exit 1
  | Ok doc ->
      let limit = if !max_paths > 0 then Some !max_paths else None in
      let ir = Ir.lower_paths doc ~prefix:!prefix ~max_paths:limit in
      let base = String.lowercase_ascii !module_name in
      let mli_path = Filename.concat !out_dir (base ^ ".mli") in
      let ml_path = Filename.concat !out_dir (base ^ ".ml") in
      write_file mli_path (Emit.emit_mli ~prefix:!prefix ir);
      write_file ml_path (Emit.emit_ml ~prefix:!prefix ir);
      Printf.printf "Generated %s and %s (%d records, %d operations)\n" mli_path
        ml_path (List.length ir.records)
        (List.length ir.operations)
