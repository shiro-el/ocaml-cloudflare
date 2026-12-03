type namespace = {
  id : string;
  title : string;
  supports_url_encoding : bool option;
}

type key_info = {
  name : string;
  expiration : int option;
  metadata : Jsont.json option;
}

let namespace_jsont =
  let make id title supports_url_encoding =
    { id; title; supports_url_encoding }
  in
  Jsont.Object.map ~kind:"KvNamespace" make
  |> Jsont.Object.mem "id" Jsont.string ~enc:(fun n -> n.id)
  |> Jsont.Object.mem "title" Jsont.string ~enc:(fun n -> n.title)
  |> Codec_util.opt_nullable "supports_url_encoding" Jsont.bool ~enc:(fun n ->
      n.supports_url_encoding)
  |> Jsont.Object.finish

let key_info_jsont =
  let make name expiration metadata = { name; expiration; metadata } in
  Jsont.Object.map ~kind:"KvKeyInfo" make
  |> Jsont.Object.mem "name" Jsont.string ~enc:(fun k -> k.name)
  |> Codec_util.opt_nullable "expiration" Jsont.int ~enc:(fun k -> k.expiration)
  |> Codec_util.opt_nullable "metadata" Jsont.json ~enc:(fun k -> k.metadata)
  |> Jsont.Object.finish

let create_ns_jsont =
  Jsont.Object.map ~kind:"CreateKvNamespace" Fun.id
  |> Jsont.Object.mem "title" Jsont.string ~enc:Fun.id
  |> Jsont.Object.finish

let namespaces_path account_id =
  Printf.sprintf "/accounts/%s/storage/kv/namespaces"
    (Codec_util.encode_segment account_id)

let namespace_path account_id namespace_id =
  Printf.sprintf "%s/%s"
    (namespaces_path account_id)
    (Codec_util.encode_segment namespace_id)

let value_path account_id namespace_id key =
  Printf.sprintf "%s/values/%s"
    (namespace_path account_id namespace_id)
    (Codec_util.encode_segment key)

let list_namespaces ~account_id ?page ?per_page () =
  let query =
    []
    |> Codec_util.add_opt_int "per_page" per_page
    |> Codec_util.add_opt_int "page" page
  in
  Request.make_page ~meth:`GET
    ~path:(namespaces_path account_id)
    ~query namespace_jsont

let create_namespace ~account_id ~title =
  let body = Request.json_body create_ns_jsont title in
  Request.make_json ~meth:`POST
    ~path:(namespaces_path account_id)
    ~body namespace_jsont

let delete_namespace ~account_id ~namespace_id =
  Request.make_unit ~meth:`DELETE
    ~path:(namespace_path account_id namespace_id)
    ()

let list_keys ~account_id ~namespace_id ?prefix ?limit ?cursor () =
  let query =
    []
    |> Codec_util.add_opt "cursor" cursor
    |> Codec_util.add_opt_int "limit" limit
    |> Codec_util.add_opt "prefix" prefix
  in
  let path = namespace_path account_id namespace_id ^ "/keys" in
  Request.make_page ~meth:`GET ~path ~query key_info_jsont

let get_value ~account_id ~namespace_id ~key =
  let path = value_path account_id namespace_id key in
  let decode (resp : Request.raw_response) =
    if resp.status >= 200 && resp.status < 300 then Ok resp.body
    else
      match Envelope.decode_unit ~status:resp.status resp.body with
      | Error _ as err -> err
      | Ok () -> Error (Error.Http { status = resp.status; body = resp.body })
  in
  Request.make_raw ~meth:`GET ~path ~headers:[ ("Accept", "*/*") ] decode

let put_value ~account_id ~namespace_id ~key ?expiration ?expiration_ttl
    ?(content_type = "application/octet-stream") value =
  let query =
    []
    |> Codec_util.add_opt_int "expiration_ttl" expiration_ttl
    |> Codec_util.add_opt_int "expiration" expiration
  in
  let path = value_path account_id namespace_id key in
  let body = Request.Raw { content_type; content = value } in
  Request.make_unit ~meth:`PUT ~path ~query ~body ()

let delete_value ~account_id ~namespace_id ~key =
  let path = value_path account_id namespace_id key in
  Request.make_unit ~meth:`DELETE ~path ()
