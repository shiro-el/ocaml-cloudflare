(** Intermediate representation and OpenAPI 3 -> IR lowering. *)

module StringSet = Set.Make (String)

type ty =
  | TString
  | TInt
  | TFloat
  | TBool
  | TJson
  | TList of ty
  | TRecord of string

type field = {
  ocaml_name : string;
  json_name : string;
  ty : ty;
  required : bool;
}

type record_def = {
  name : string;
  doc_comment : string option;
  fields : field list;
}

type param = {
  ocaml_name : string;
  wire_name : string;
  location : [ `Path | `Query ];
  ty : [ `String | `Int | `Bool ];
  required : bool;
}

type response_kind = Resp_unit | Resp_json of ty | Resp_page of ty

type operation = {
  fn_name : string;
  meth : string;
  path : string;
  summary : string option;
  path_params : param list;
  query_params : param list;
  has_json_body : bool;
  response : response_kind;
}

type module_ir = { records : record_def list; operations : operation list }

type ctx = {
  doc : Openapi.doc;
  records_tbl : (string, record_def) Hashtbl.t;
  mutable records_order : string list;
  used_type_names : (string, unit) Hashtbl.t;
  schema_to_type : (string, string) Hashtbl.t;
}

let create_ctx doc =
  {
    doc;
    records_tbl = Hashtbl.create 64;
    records_order = [];
    used_type_names = Hashtbl.create 64;
    schema_to_type = Hashtbl.create 64;
  }

let alloc_type_name ctx raw_name =
  let base = Naming.type_ident raw_name in
  if not (Hashtbl.mem ctx.used_type_names base) then (
    Hashtbl.add ctx.used_type_names base ();
    base)
  else
    let rec loop n =
      let candidate = Printf.sprintf "%s_%d" base n in
      if not (Hashtbl.mem ctx.used_type_names candidate) then (
        Hashtbl.add ctx.used_type_names candidate ();
        candidate)
      else loop (n + 1)
    in
    loop 2

(** Collects merged object properties, required names, and whether [allOf]
    references a collection envelope. *)
let rec collect_object_props doc ~visited j =
  let ref_name_opt, resolved = Openapi.resolve_schema doc j in
  let is_collection_ref =
    match ref_name_opt with
    | Some n ->
        let low = String.lowercase_ascii n in
        String.ends_with ~suffix:"collection" low
    | None -> false
  in
  let visited =
    match ref_name_opt with
    | Some n -> StringSet.add n visited
    | None -> visited
  in
  let own_props =
    match Openapi.mem_object "properties" resolved with
    | Some mems -> List.map (fun ((k, _), v) -> (k, v)) mems
    | None -> []
  in
  let own_req =
    match Openapi.mem_array "required" resolved with
    | Some items ->
        List.fold_left
          (fun acc item ->
            match Openapi.as_string item with
            | Some s -> StringSet.add s acc
            | None -> acc)
          StringSet.empty items
    | None -> StringSet.empty
  in
  match Openapi.mem_array "allOf" resolved with
  | None -> (own_props, own_req, is_collection_ref)
  | Some branches ->
      List.fold_left
        (fun (acc_props, acc_req, acc_coll) branch ->
          let b_ref, _ = Openapi.resolve_schema doc branch in
          let already =
            match b_ref with Some n -> StringSet.mem n visited | None -> false
          in
          if already then (acc_props, acc_req, acc_coll)
          else
            let bp, br, bc = collect_object_props doc ~visited branch in
            (* Later branches override earlier definitions of the same property *)
            let merged =
              List.fold_left
                (fun ps (k, v) -> (k, v) :: List.remove_assoc k ps)
                acc_props bp
            in
            (merged, StringSet.union acc_req br, acc_coll || bc))
        (own_props, own_req, is_collection_ref)
        branches

let is_nullable_schema doc j =
  let _, r = Openapi.resolve_schema doc j in
  if Openapi.mem_bool "nullable" r = Some true then true
  else
    match Openapi.mem_array "allOf" r with
    | None -> false
    | Some branches ->
        List.exists
          (fun b ->
            let _, br = Openapi.resolve_schema doc b in
            Openapi.mem_bool "nullable" br = Some true)
          branches

(** If [j] is an [allOf] wrapper around a single [$ref] plus metadata-only
    branches (such as [nullable], [description], [readOnly]), unwrap to that
    [$ref] so we reuse the named record type instead of duplicating it. *)
let unwrap_single_ref_allof j =
  match Openapi.mem_array "allOf" j with
  | Some branches ->
      let ref_branches, rest =
        List.partition
          (fun b -> Option.is_some (Openapi.mem_string "$ref" b))
          branches
      in
      let rest_has_props =
        List.exists
          (fun b ->
            Option.is_some (Openapi.mem_object "properties" b)
            || Option.is_some (Openapi.mem_array "allOf" b))
          rest
      in
      if List.length ref_branches = 1 && not rest_has_props then
        List.hd ref_branches
      else j
  | None -> j

let rec lower_schema ctx ~visited ~hint j =
  let j = unwrap_single_ref_allof j in
  let ref_name_opt, resolved = Openapi.resolve_schema ctx.doc j in
  match ref_name_opt with
  | Some ref_name when StringSet.mem ref_name visited -> TJson
  | _ -> (
      let visited =
        match ref_name_opt with
        | Some n -> StringSet.add n visited
        | None -> visited
      in
      let name_hint = Option.value ref_name_opt ~default:hint in
      match ref_name_opt with
      | Some rn when Hashtbl.mem ctx.schema_to_type rn ->
          TRecord (Hashtbl.find ctx.schema_to_type rn)
      | _ -> (
          (* If oneOf / anyOf present without concrete properties, keep as TJson *)
          let has_union =
            Option.is_some (Openapi.mem "oneOf" resolved)
            || Option.is_some (Openapi.mem "anyOf" resolved)
          in
          let props, req_set, _ =
            collect_object_props ctx.doc ~visited resolved
          in
          let schema_type = Openapi.mem_string "type" resolved in
          if (not has_union) && props <> [] then (
            let tname = alloc_type_name ctx name_hint in
            (match ref_name_opt with
            | Some rn -> Hashtbl.replace ctx.schema_to_type rn tname
            | None -> ());
            let used_fields = Hashtbl.create 16 in
            let fields =
              List.rev props
              |> List.map (fun (json_name, prop_schema) ->
                  let base = Naming.ident json_name in
                  let ocaml_name =
                    if not (Hashtbl.mem used_fields base) then (
                      Hashtbl.add used_fields base ();
                      base)
                    else
                      let rec loop i =
                        let c = Printf.sprintf "%s_%d" base i in
                        if not (Hashtbl.mem used_fields c) then (
                          Hashtbl.add used_fields c ();
                          c)
                        else loop (i + 1)
                      in
                      loop 2
                  in
                  let prop_nullable = is_nullable_schema ctx.doc prop_schema in
                  let required =
                    StringSet.mem json_name req_set && not prop_nullable
                  in
                  let fhint = Printf.sprintf "%s_%s" name_hint json_name in
                  let ty = lower_schema ctx ~visited ~hint:fhint prop_schema in
                  { ocaml_name; json_name; ty; required })
            in
            let doc_comment = Openapi.mem_string "description" resolved in
            Hashtbl.replace ctx.records_tbl tname
              { name = tname; doc_comment; fields };
            ctx.records_order <- tname :: ctx.records_order;
            TRecord tname)
          else
            match schema_type with
            | Some "string" -> TString
            | Some "integer" -> TInt
            | Some "number" -> TFloat
            | Some "boolean" -> TBool
            | Some "array" -> (
                match Openapi.mem "items" resolved with
                | Some item_s ->
                    TList
                      (lower_schema ctx ~visited ~hint:(name_hint ^ "_item")
                         item_s)
                | None -> TList TJson)
            | _ -> TJson))

let lower_response ctx ~op_name op_obj =
  let resp_opt =
    match Openapi.mem "responses" op_obj with
    | Some resps -> (
        match Openapi.mem "200" resps with
        | Some r -> Some r
        | None -> Openapi.mem "201" resps)
    | None -> None
  in
  match resp_opt with
  | None -> Resp_unit
  | Some r -> (
      let r = Openapi.resolve_response ctx.doc r in
      let schema_opt =
        Option.bind (Openapi.mem "content" r) (fun c ->
            Option.bind
              (Openapi.mem "application/json" c)
              (Openapi.mem "schema"))
      in
      match schema_opt with
      | None -> Resp_unit
      | Some schema -> (
          let props, _req, is_coll =
            collect_object_props ctx.doc ~visited:StringSet.empty schema
          in
          let has_result_info = List.mem_assoc "result_info" props in
          match List.assoc_opt "result" props with
          | None -> Resp_unit
          | Some res_schema -> (
              let _, res_resolved = Openapi.resolve_schema ctx.doc res_schema in
              match
                ( Openapi.mem_string "type" res_resolved,
                  Openapi.mem "items" res_resolved )
              with
              | Some "array", Some item_s when is_coll || has_result_info ->
                  let item_ty =
                    lower_schema ctx ~visited:StringSet.empty
                      ~hint:(op_name ^ "_item") item_s
                  in
                  Resp_page item_ty
              | _ ->
                  let ty =
                    lower_schema ctx ~visited:StringSet.empty
                      ~hint:(op_name ^ "_result") res_schema
                  in
                  if
                    ty = TJson
                    && Openapi.mem_bool "nullable" res_resolved = Some true
                  then Resp_unit
                  else Resp_json ty)))

let parse_param doc p_json =
  let p = Openapi.resolve_parameter doc p_json in
  match (Openapi.mem_string "name" p, Openapi.mem_string "in" p) with
  | Some wire_name, Some (("path" | "query") as loc) ->
      let location = if loc = "path" then `Path else `Query in
      let required =
        location = `Path
        || Option.value (Openapi.mem_bool "required" p) ~default:false
      in
      let ty =
        match Openapi.mem "schema" p with
        | Some s -> (
            let _, sr = Openapi.resolve_schema doc s in
            match Openapi.mem_string "type" sr with
            | Some "integer" -> `Int
            | Some "boolean" -> `Bool
            | _ -> `String)
        | None -> `String
      in
      Some
        {
          ocaml_name = Naming.ident wire_name;
          wire_name;
          location;
          ty;
          required;
        }
  | _ -> None

let has_json_request_body doc op_obj =
  match Openapi.mem "requestBody" op_obj with
  | None -> false
  | Some rb ->
      let rb = Openapi.resolve_request_body doc rb in
      Option.is_some
        (Option.bind (Openapi.mem "content" rb)
           (Openapi.mem "application/json"))

let dedup_params params =
  let seen = Hashtbl.create 8 in
  List.filter
    (fun p ->
      if Hashtbl.mem seen p.ocaml_name then false
      else (
        Hashtbl.add seen p.ocaml_name ();
        true))
    params

let derive_fn_name ~used ~prefix ~meth ~path op_obj =
  let raw =
    match Openapi.mem_string "operationId" op_obj with
    | Some id when String.length id > 0 -> id
    | _ ->
        let suffix =
          if String.starts_with ~prefix path then
            String.sub path (String.length prefix)
              (String.length path - String.length prefix)
          else path
        in
        meth ^ "_" ^ suffix
  in
  let base = Naming.ident raw in
  if not (Hashtbl.mem used base) then (
    Hashtbl.add used base ();
    base)
  else
    let rec loop n =
      let c = Printf.sprintf "%s_%d" base n in
      if not (Hashtbl.mem used c) then (
        Hashtbl.add used c ();
        c)
      else loop (n + 1)
    in
    loop 2

let lower_paths doc ~prefix ~max_paths =
  let ctx = create_ctx doc in
  let used_fns = Hashtbl.create 32 in
  let all_paths =
    match Openapi.mem_object "paths" doc.root with
    | Some mems ->
        mems
        |> List.filter (fun ((p, _), _) -> String.starts_with ~prefix p)
        |> List.sort (fun ((a, _), _) ((b, _), _) -> String.compare a b)
    | None -> []
  in
  let selected_paths =
    match max_paths with
    | Some n -> List.filteri (fun i _ -> i < n) all_paths
    | None -> all_paths
  in
  let methods =
    [
      ("get", "`GET");
      ("post", "`POST");
      ("put", "`PUT");
      ("patch", "`PATCH");
      ("delete", "`DELETE");
    ]
  in
  let operations =
    List.concat_map
      (fun ((path, _), path_item) ->
        let shared_params =
          match Openapi.mem_array "parameters" path_item with
          | Some ps -> List.filter_map (parse_param doc) ps
          | None -> []
        in
        List.filter_map
          (fun (m_key, m_ctor) ->
            match Openapi.mem m_key path_item with
            | None -> None
            | Some op_obj ->
                let op_params =
                  match Openapi.mem_array "parameters" op_obj with
                  | Some ps -> List.filter_map (parse_param doc) ps
                  | None -> []
                in
                let all_p = dedup_params (op_params @ shared_params) in
                let path_params =
                  List.filter (fun p -> p.location = `Path) all_p
                in
                let query_params =
                  List.filter (fun p -> p.location = `Query) all_p
                in
                let fn_name =
                  derive_fn_name ~used:used_fns ~prefix ~meth:m_key ~path op_obj
                in
                let summary = Openapi.mem_string "summary" op_obj in
                let has_json_body = has_json_request_body doc op_obj in
                let response = lower_response ctx ~op_name:fn_name op_obj in
                Some
                  {
                    fn_name;
                    meth = m_ctor;
                    path;
                    summary;
                    path_params;
                    query_params;
                    has_json_body;
                    response;
                  })
          methods)
      selected_paths
  in
  let records =
    List.rev ctx.records_order |> List.map (Hashtbl.find ctx.records_tbl)
  in
  { records; operations }
