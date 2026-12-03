(** OpenAPI 3 JSON loading and reference resolution on top of [Jsont.json]. *)

type doc = {
  root : Jsont.json;
  schemas : (string, Jsont.json) Hashtbl.t;
  parameters : (string, Jsont.json) Hashtbl.t;
  responses : (string, Jsont.json) Hashtbl.t;
  request_bodies : (string, Jsont.json) Hashtbl.t;
}

let as_object = function Jsont.Object (mems, _) -> Some mems | _ -> None
let as_array = function Jsont.Array (items, _) -> Some items | _ -> None
let as_string = function Jsont.String (s, _) -> Some s | _ -> None
let as_bool = function Jsont.Bool (b, _) -> Some b | _ -> None

let mem name = function
  | Jsont.Object (mems, _) -> (
      match Jsont.Json.find_mem name mems with
      | Some (_, v) -> Some v
      | None -> None)
  | _ -> None

let mem_string name j = Option.bind (mem name j) as_string
let mem_bool name j = Option.bind (mem name j) as_bool
let mem_array name j = Option.bind (mem name j) as_array
let mem_object name j = Option.bind (mem name j) as_object

let index_section root section =
  let tbl = Hashtbl.create 256 in
  (match Option.bind (mem "components" root) (mem section) with
  | Some (Jsont.Object (mems, _)) ->
      List.iter (fun ((k, _), v) -> Hashtbl.replace tbl k v) mems
  | _ -> ());
  tbl

let load_file path =
  let ic = open_in_bin path in
  let content =
    Fun.protect
      ~finally:(fun () -> close_in_noerr ic)
      (fun () ->
        let len = in_channel_length ic in
        really_input_string ic len)
  in
  match Jsont_bytesrw.decode_string Jsont.json content with
  | Error msg -> Error msg
  | Ok root ->
      Ok
        {
          root;
          schemas = index_section root "schemas";
          parameters = index_section root "parameters";
          responses = index_section root "responses";
          request_bodies = index_section root "requestBodies";
        }

let ref_name ~prefix ref_str =
  if String.starts_with ~prefix ref_str then
    Some
      (String.sub ref_str (String.length prefix)
         (String.length ref_str - String.length prefix))
  else None

let resolve_ref tbl ~prefix j =
  match mem_string "$ref" j with
  | Some r -> (
      match ref_name ~prefix r with
      | Some name -> (
          match Hashtbl.find_opt tbl name with
          | Some target -> (Some name, target)
          | None -> (Some name, j))
      | None -> (None, j))
  | None -> (None, j)

let resolve_schema doc j =
  resolve_ref doc.schemas ~prefix:"#/components/schemas/" j

let resolve_parameter doc j =
  snd (resolve_ref doc.parameters ~prefix:"#/components/parameters/" j)

let resolve_response doc j =
  snd (resolve_ref doc.responses ~prefix:"#/components/responses/" j)

let resolve_request_body doc j =
  snd (resolve_ref doc.request_bodies ~prefix:"#/components/requestBodies/" j)
