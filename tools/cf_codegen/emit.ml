(** Emits [.mli] and [.ml] OCaml modules using [jsont] and [Cloudflare.Request].
*)

open Ir

let rec ocaml_type_of = function
  | TString -> "string"
  | TInt -> "int"
  | TFloat -> "float"
  | TBool -> "bool"
  | TJson -> "Jsont.json"
  | TList inner -> Printf.sprintf "%s list" (ocaml_type_of inner)
  | TRecord name -> name

let rec jsont_expr_of = function
  | TString -> "Jsont.string"
  | TInt -> "Jsont.int"
  | TFloat -> "Jsont.number"
  | TBool -> "Jsont.bool"
  | TJson -> "Jsont.json"
  | TList inner -> Printf.sprintf "(Jsont.list %s)" (jsont_expr_of inner)
  | TRecord name -> Printf.sprintf "%s_jsont" name

let field_type_str (f : field) =
  let base = ocaml_type_of f.ty in
  if f.required then base else base ^ " option"

let param_type_str = function
  | `String -> "string"
  | `Int -> "int"
  | `Bool -> "bool"

let emit_record_type buf (r : record_def) =
  (match r.doc_comment with
  | Some d when String.length (Naming.escape_odoc d) > 0 ->
      Printf.bprintf buf "(** %s *)\n" (Naming.escape_odoc d)
  | _ -> ());
  Printf.bprintf buf "type %s = {\n" r.name;
  List.iter
    (fun (f : field) ->
      Printf.bprintf buf "  %s : %s;\n" f.ocaml_name (field_type_str f))
    r.fields;
  Buffer.add_string buf "}\n\n"

let emit_record_codec buf (r : record_def) =
  Printf.bprintf buf "let %s_jsont : %s Jsont.t =\n" r.name r.name;
  Buffer.add_string buf "  let make";
  List.iter (fun (f : field) -> Printf.bprintf buf " %s" f.ocaml_name) r.fields;
  Printf.bprintf buf " : %s = {" r.name;
  List.iter (fun (f : field) -> Printf.bprintf buf " %s;" f.ocaml_name) r.fields;
  Buffer.add_string buf " } in\n";
  Printf.bprintf buf "  Jsont.Object.map ~kind:%S make\n" r.name;
  List.iter
    (fun (f : field) ->
      let codec = jsont_expr_of f.ty in
      if f.required then
        Printf.bprintf buf
          "  |> Jsont.Object.mem %S %s ~enc:(fun (x : %s) -> x.%s)\n"
          f.json_name codec r.name f.ocaml_name
      else
        Printf.bprintf buf
          "  |> Codec_util.opt_nullable %S %s ~enc:(fun (x : %s) -> x.%s)\n"
          f.json_name codec r.name f.ocaml_name)
    r.fields;
  Buffer.add_string buf "  |> Jsont.Object.finish\n\n"

let response_type_str = function
  | Resp_unit -> "unit Request.t"
  | Resp_json ty -> Printf.sprintf "%s Request.t" (ocaml_type_of ty)
  | Resp_page ty ->
      Printf.sprintf "%s Pagination.page Request.t" (ocaml_type_of ty)

let emit_op_sig buf (op : operation) =
  Printf.bprintf buf "val %s :\n" op.fn_name;
  List.iter
    (fun (p : param) ->
      Printf.bprintf buf "  %s:%s ->\n" p.ocaml_name (param_type_str p.ty))
    op.path_params;
  List.iter
    (fun (p : param) ->
      Printf.bprintf buf "  ?%s:%s ->\n" p.ocaml_name (param_type_str p.ty))
    op.query_params;
  if op.has_json_body then Buffer.add_string buf "  ?body:Jsont.json ->\n";
  Printf.bprintf buf "  unit ->\n  %s\n" (response_type_str op.response);
  match op.summary with
  | Some s when String.length (Naming.escape_odoc s) > 0 ->
      Printf.bprintf buf "(** %s ([%s %s]). *)\n\n" (Naming.escape_odoc s)
        op.meth op.path
  | _ -> Printf.bprintf buf "(** [%s %s]. *)\n\n" op.meth op.path

(** Splits an OpenAPI template path such as [/accounts/{account_id}/pages] into
    literal and parameter segments. *)
let parse_path_segments path =
  let len = String.length path in
  let rec loop i acc =
    if i >= len then List.rev acc
    else
      match String.index_from_opt path i '{' with
      | None ->
          let lit = String.sub path i (len - i) in
          List.rev (`Lit lit :: acc)
      | Some open_i -> (
          let acc =
            if open_i > i then `Lit (String.sub path i (open_i - i)) :: acc
            else acc
          in
          match String.index_from_opt path (open_i + 1) '}' with
          | None ->
              let lit = String.sub path open_i (len - open_i) in
              List.rev (`Lit lit :: acc)
          | Some close_i ->
              let name = String.sub path (open_i + 1) (close_i - open_i - 1) in
              loop (close_i + 1) (`Param name :: acc))
  in
  loop 0 []

let path_expr (op : operation) =
  let param_by_wire =
    List.map (fun (p : param) -> (p.wire_name, p)) op.path_params
  in
  let parts =
    parse_path_segments op.path
    |> List.map (function
      | `Lit s -> Printf.sprintf "%S" s
      | `Param wire -> (
          match List.assoc_opt wire param_by_wire with
          | Some p ->
              let to_str =
                match p.ty with
                | `String -> p.ocaml_name
                | `Int -> Printf.sprintf "(Int.to_string %s)" p.ocaml_name
                | `Bool -> Printf.sprintf "(Bool.to_string %s)" p.ocaml_name
              in
              Printf.sprintf "(Codec_util.encode_segment %s)" to_str
          | None -> Printf.sprintf "%S" ("{" ^ wire ^ "}")))
  in
  match parts with
  | [] -> "\"\""
  | [ single ] -> single
  | many -> Printf.sprintf "String.concat \"\" [ %s ]" (String.concat "; " many)

let emit_op_impl buf (op : operation) =
  Printf.bprintf buf "let %s" op.fn_name;
  List.iter
    (fun (p : param) -> Printf.bprintf buf " ~%s" p.ocaml_name)
    op.path_params;
  List.iter
    (fun (p : param) -> Printf.bprintf buf " ?%s" p.ocaml_name)
    op.query_params;
  if op.has_json_body then Buffer.add_string buf " ?body";
  Buffer.add_string buf " () =\n";
  Printf.bprintf buf "  let path = %s in\n" (path_expr op);
  if op.query_params <> [] then (
    Buffer.add_string buf "  let query =\n    []\n";
    List.iter
      (fun (p : param) ->
        let helper =
          match p.ty with
          | `String -> "Codec_util.add_opt"
          | `Int -> "Codec_util.add_opt_int"
          | `Bool -> "Codec_util.add_opt_bool"
        in
        Printf.bprintf buf "    |> %s %S %s\n" helper p.wire_name p.ocaml_name)
      (List.rev op.query_params);
    Buffer.add_string buf "  in\n");
  if op.has_json_body then
    Buffer.add_string buf
      "  let body = match body with None -> Request.Empty | Some j -> \
       Request.json_body Jsont.json j in\n";
  let q_arg = if op.query_params <> [] then " ~query" else "" in
  let b_arg = if op.has_json_body then " ~body" else "" in
  match op.response with
  | Resp_unit ->
      Printf.bprintf buf "  Request.make_unit ~meth:%s ~path%s%s ()\n\n" op.meth
        q_arg b_arg
  | Resp_json ty ->
      Printf.bprintf buf "  Request.make_json ~meth:%s ~path%s%s %s\n\n" op.meth
        q_arg b_arg (jsont_expr_of ty)
  | Resp_page ty ->
      Printf.bprintf buf "  Request.make_page ~meth:%s ~path%s %s\n\n" op.meth
        q_arg (jsont_expr_of ty)

let emit_mli ~prefix (ir : module_ir) =
  let buf = Buffer.create 4096 in
  Printf.bprintf buf
    "(* Generated by cf_codegen from cloudflare/api-schemas (prefix: %s). Do \
     not edit by hand. *)\n\n"
    prefix;
  Printf.bprintf buf
    "(** Auto-generated Cloudflare API bindings for [%s]. *)\n\n"
    (Naming.escape_odoc prefix);
  List.iter (emit_record_type buf) ir.records;
  List.iter
    (fun (r : record_def) ->
      Printf.bprintf buf "val %s_jsont : %s Jsont.t\n" r.name r.name)
    ir.records;
  if ir.records <> [] then Buffer.add_char buf '\n';
  List.iter (emit_op_sig buf) ir.operations;
  Buffer.contents buf

let emit_ml ~prefix (ir : module_ir) =
  let buf = Buffer.create 8192 in
  Printf.bprintf buf
    "(* Generated by cf_codegen from cloudflare/api-schemas (prefix: %s). Do \
     not edit by hand. *)\n\n"
    prefix;
  List.iter (emit_record_type buf) ir.records;
  List.iter (emit_record_codec buf) ir.records;
  List.iter (emit_op_impl buf) ir.operations;
  Buffer.contents buf
