type script = {
  id : string;
  etag : string option;
  handlers : string list;
  usage_model : string option;
  compatibility_date : string option;
  created_on : string option;
  modified_on : string option;
}

type subdomain = { subdomain : string }

let script_jsont =
  let make id etag handlers usage_model compatibility_date created_on
      modified_on : script =
    {
      id;
      etag;
      handlers;
      usage_model;
      compatibility_date;
      created_on;
      modified_on;
    }
  in
  Jsont.Object.map ~kind:"WorkerScript" make
  |> Jsont.Object.mem "id" Jsont.string ~enc:(fun (s : script) -> s.id)
  |> Codec_util.opt_nullable "etag" Jsont.string ~enc:(fun (s : script) ->
      s.etag)
  |> Jsont.Object.mem "handlers" (Jsont.list Jsont.string) ~dec_absent:[]
       ~enc:(fun (s : script) -> s.handlers)
  |> Codec_util.opt_nullable "usage_model" Jsont.string
       ~enc:(fun (s : script) -> s.usage_model)
  |> Codec_util.opt_nullable "compatibility_date" Jsont.string
       ~enc:(fun (s : script) -> s.compatibility_date)
  |> Codec_util.opt_nullable "created_on" Jsont.string ~enc:(fun (s : script) ->
      s.created_on)
  |> Codec_util.opt_nullable "modified_on" Jsont.string
       ~enc:(fun (s : script) -> s.modified_on)
  |> Jsont.Object.finish

let subdomain_jsont =
  let make subdomain : subdomain = { subdomain } in
  Jsont.Object.map ~kind:"WorkersSubdomain" make
  |> Jsont.Object.mem "subdomain" Jsont.string ~enc:(fun (s : subdomain) ->
      s.subdomain)
  |> Jsont.Object.finish

let scripts_path account_id =
  Printf.sprintf "/accounts/%s/workers/scripts"
    (Codec_util.encode_segment account_id)

let script_path account_id script_name =
  Printf.sprintf "%s/%s" (scripts_path account_id)
    (Codec_util.encode_segment script_name)

let list_scripts ~account_id () =
  Request.make_page ~meth:`GET ~path:(scripts_path account_id) script_jsont

let get_script ~account_id ~script_name =
  let path = script_path account_id script_name in
  let decode (resp : Request.raw_response) =
    if resp.status >= 200 && resp.status < 300 then Ok resp.body
    else
      match Envelope.decode_unit ~status:resp.status resp.body with
      | Error _ as err -> err
      | Ok () -> Error (Error.Http { status = resp.status; body = resp.body })
  in
  Request.make_raw ~meth:`GET ~path
    ~headers:[ ("Accept", "application/javascript") ]
    decode

let upload_script ~account_id ~script_name
    ?(content_type = "application/javascript") source =
  let path = script_path account_id script_name in
  let body = Request.Raw { content_type; content = source } in
  Request.make_json ~meth:`PUT ~path ~body script_jsont

let delete_script ~account_id ~script_name ?force () =
  let query = [] |> Codec_util.add_opt_bool "force" force in
  Request.make_unit ~meth:`DELETE
    ~path:(script_path account_id script_name)
    ~query ()

let get_subdomain ~account_id =
  let path =
    Printf.sprintf "/accounts/%s/workers/subdomain"
      (Codec_util.encode_segment account_id)
  in
  Request.make_json ~meth:`GET ~path subdomain_jsont
