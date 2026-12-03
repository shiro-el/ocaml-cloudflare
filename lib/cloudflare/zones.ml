type status =
  | Active
  | Pending
  | Initializing
  | Moved
  | Deleted
  | Deactivated
  | Unknown of string

type zone_type = Full | Partial | Secondary | Unknown_type of string
type account_ref = { id : string; name : string option }

type zone = {
  id : string;
  name : string;
  status : status;
  paused : bool;
  zone_type : zone_type;
  name_servers : string list;
  account : account_ref option;
  created_on : string option;
  modified_on : string option;
}

let status_to_string = function
  | Active -> "active"
  | Pending -> "pending"
  | Initializing -> "initializing"
  | Moved -> "moved"
  | Deleted -> "deleted"
  | Deactivated -> "deactivated"
  | Unknown s -> s

let status_of_string = function
  | "active" -> Active
  | "pending" -> Pending
  | "initializing" -> Initializing
  | "moved" -> Moved
  | "deleted" -> Deleted
  | "deactivated" -> Deactivated
  | s -> Unknown s

let status_jsont =
  Jsont.map ~kind:"ZoneStatus" ~dec:status_of_string ~enc:status_to_string
    Jsont.string

let zone_type_to_string = function
  | Full -> "full"
  | Partial -> "partial"
  | Secondary -> "secondary"
  | Unknown_type s -> s

let zone_type_of_string = function
  | "full" -> Full
  | "partial" -> Partial
  | "secondary" -> Secondary
  | s -> Unknown_type s

let zone_type_jsont =
  Jsont.map ~kind:"ZoneType" ~dec:zone_type_of_string ~enc:zone_type_to_string
    Jsont.string

let account_ref_jsont =
  let make id name : account_ref = { id; name } in
  Jsont.Object.map ~kind:"ZoneAccountRef" make
  |> Jsont.Object.mem "id" Jsont.string ~enc:(fun (a : account_ref) -> a.id)
  |> Codec_util.opt_nullable "name" Jsont.string ~enc:(fun (a : account_ref) ->
      a.name)
  |> Jsont.Object.finish

let zone_jsont =
  let make id name status paused zone_type name_servers account created_on
      modified_on =
    {
      id;
      name;
      status;
      paused;
      zone_type;
      name_servers;
      account;
      created_on;
      modified_on;
    }
  in
  Jsont.Object.map ~kind:"Zone" make
  |> Jsont.Object.mem "id" Jsont.string ~enc:(fun z -> z.id)
  |> Jsont.Object.mem "name" Jsont.string ~enc:(fun z -> z.name)
  |> Jsont.Object.mem "status" status_jsont ~dec_absent:(Unknown "")
       ~enc:(fun z -> z.status)
  |> Jsont.Object.mem "paused" Jsont.bool ~dec_absent:false ~enc:(fun z ->
      z.paused)
  |> Jsont.Object.mem "type" zone_type_jsont ~dec_absent:Full ~enc:(fun z ->
      z.zone_type)
  |> Jsont.Object.mem "name_servers" (Jsont.list Jsont.string) ~dec_absent:[]
       ~enc:(fun z -> z.name_servers)
  |> Codec_util.opt_nullable "account" account_ref_jsont ~enc:(fun z ->
      z.account)
  |> Codec_util.opt_nullable "created_on" Jsont.string ~enc:(fun z ->
      z.created_on)
  |> Codec_util.opt_nullable "modified_on" Jsont.string ~enc:(fun z ->
      z.modified_on)
  |> Jsont.Object.finish

type create_body = {
  c_name : string;
  c_account : account_ref;
  c_type : zone_type option;
  c_jump_start : bool option;
}

let create_body_jsont =
  let make c_name c_account c_type c_jump_start =
    { c_name; c_account; c_type; c_jump_start }
  in
  Jsont.Object.map ~kind:"CreateZone" make
  |> Jsont.Object.mem "name" Jsont.string ~enc:(fun b -> b.c_name)
  |> Jsont.Object.mem "account" account_ref_jsont ~enc:(fun b -> b.c_account)
  |> Codec_util.opt_nullable "type" zone_type_jsont ~enc:(fun b -> b.c_type)
  |> Codec_util.opt_nullable "jump_start" Jsont.bool ~enc:(fun b ->
      b.c_jump_start)
  |> Jsont.Object.finish

type purge_body = {
  purge_everything : bool option;
  files : string list option;
  tags : string list option;
  hosts : string list option;
  prefixes : string list option;
}

let purge_body_jsont =
  let make purge_everything files tags hosts prefixes =
    { purge_everything; files; tags; hosts; prefixes }
  in
  Jsont.Object.map ~kind:"PurgeCache" make
  |> Codec_util.opt_nullable "purge_everything" Jsont.bool ~enc:(fun b ->
      b.purge_everything)
  |> Codec_util.opt_nullable "files" (Jsont.list Jsont.string) ~enc:(fun b ->
      b.files)
  |> Codec_util.opt_nullable "tags" (Jsont.list Jsont.string) ~enc:(fun b ->
      b.tags)
  |> Codec_util.opt_nullable "hosts" (Jsont.list Jsont.string) ~enc:(fun b ->
      b.hosts)
  |> Codec_util.opt_nullable "prefixes" (Jsont.list Jsont.string) ~enc:(fun b ->
      b.prefixes)
  |> Jsont.Object.finish

let list ?name ?status ?account_id ?page ?per_page () =
  let query =
    []
    |> Codec_util.add_opt_int "per_page" per_page
    |> Codec_util.add_opt_int "page" page
    |> Codec_util.add_opt "account.id" account_id
    |> Codec_util.add_opt "status" (Option.map status_to_string status)
    |> Codec_util.add_opt "name" name
  in
  Request.make_page ~meth:`GET ~path:"/zones" ~query zone_jsont

let get ~zone_id =
  let path = Printf.sprintf "/zones/%s" (Codec_util.encode_segment zone_id) in
  Request.make_json ~meth:`GET ~path zone_jsont

let create ~name ~account_id ?zone_type ?jump_start () =
  let payload =
    {
      c_name = name;
      c_account = { id = account_id; name = None };
      c_type = zone_type;
      c_jump_start = jump_start;
    }
  in
  let body = Request.json_body create_body_jsont payload in
  Request.make_json ~meth:`POST ~path:"/zones" ~body zone_jsont

let delete ~zone_id =
  let path = Printf.sprintf "/zones/%s" (Codec_util.encode_segment zone_id) in
  Request.make_json ~meth:`DELETE ~path Codec_util.id_result_jsont

let purge_cache ~zone_id ?purge_everything ?files ?tags ?hosts ?prefixes () =
  let path =
    Printf.sprintf "/zones/%s/purge_cache" (Codec_util.encode_segment zone_id)
  in
  let payload = { purge_everything; files; tags; hosts; prefixes } in
  let body = Request.json_body purge_body_jsont payload in
  Request.make_json ~meth:`POST ~path ~body Codec_util.id_result_jsont
