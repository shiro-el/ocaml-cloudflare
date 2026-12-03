type record_type =
  | A
  | AAAA
  | CNAME
  | TXT
  | MX
  | NS
  | SRV
  | CAA
  | PTR
  | HTTPS
  | SVCB
  | Other of string

type record = {
  id : string;
  record_type : record_type;
  name : string;
  content : string;
  ttl : int;
  proxied : bool option;
  proxiable : bool option;
  priority : int option;
  comment : string option;
  tags : string list;
  created_on : string option;
  modified_on : string option;
}

type record_input = {
  record_type : record_type;
  name : string;
  content : string;
  ttl : int option;
  proxied : bool option;
  priority : int option;
  comment : string option;
  tags : string list option;
}

let record_type_to_string = function
  | A -> "A"
  | AAAA -> "AAAA"
  | CNAME -> "CNAME"
  | TXT -> "TXT"
  | MX -> "MX"
  | NS -> "NS"
  | SRV -> "SRV"
  | CAA -> "CAA"
  | PTR -> "PTR"
  | HTTPS -> "HTTPS"
  | SVCB -> "SVCB"
  | Other s -> s

let record_type_of_string = function
  | "A" -> A
  | "AAAA" -> AAAA
  | "CNAME" -> CNAME
  | "TXT" -> TXT
  | "MX" -> MX
  | "NS" -> NS
  | "SRV" -> SRV
  | "CAA" -> CAA
  | "PTR" -> PTR
  | "HTTPS" -> HTTPS
  | "SVCB" -> SVCB
  | s -> Other s

let record_type_jsont =
  Jsont.map ~kind:"DnsRecordType" ~dec:record_type_of_string
    ~enc:record_type_to_string Jsont.string

let record_jsont =
  let make id record_type name content ttl proxied proxiable priority comment
      tags created_on modified_on =
    {
      id;
      record_type;
      name;
      content;
      ttl;
      proxied;
      proxiable;
      priority;
      comment;
      tags;
      created_on;
      modified_on;
    }
  in
  Jsont.Object.map ~kind:"DnsRecord" make
  |> Jsont.Object.mem "id" Jsont.string ~enc:(fun (r : record) -> r.id)
  |> Jsont.Object.mem "type" record_type_jsont ~enc:(fun (r : record) ->
      r.record_type)
  |> Jsont.Object.mem "name" Jsont.string ~enc:(fun (r : record) -> r.name)
  |> Jsont.Object.mem "content" Jsont.string ~dec_absent:""
       ~enc:(fun (r : record) -> r.content)
  |> Jsont.Object.mem "ttl" Jsont.int ~dec_absent:1 ~enc:(fun (r : record) ->
      r.ttl)
  |> Codec_util.opt_nullable "proxied" Jsont.bool ~enc:(fun (r : record) ->
      r.proxied)
  |> Codec_util.opt_nullable "proxiable" Jsont.bool ~enc:(fun (r : record) ->
      r.proxiable)
  |> Codec_util.opt_nullable "priority" Jsont.int ~enc:(fun (r : record) ->
      r.priority)
  |> Codec_util.opt_nullable "comment" Jsont.string ~enc:(fun (r : record) ->
      r.comment)
  |> Jsont.Object.mem "tags" (Jsont.list Jsont.string) ~dec_absent:[]
       ~enc:(fun (r : record) -> r.tags)
  |> Codec_util.opt_nullable "created_on" Jsont.string ~enc:(fun (r : record) ->
      r.created_on)
  |> Codec_util.opt_nullable "modified_on" Jsont.string
       ~enc:(fun (r : record) -> r.modified_on)
  |> Jsont.Object.finish

let record_input_jsont =
  let make record_type name content ttl proxied priority comment tags =
    { record_type; name; content; ttl; proxied; priority; comment; tags }
  in
  Jsont.Object.map ~kind:"DnsRecordInput" make
  |> Jsont.Object.mem "type" record_type_jsont ~enc:(fun r -> r.record_type)
  |> Jsont.Object.mem "name" Jsont.string ~enc:(fun r -> r.name)
  |> Jsont.Object.mem "content" Jsont.string ~enc:(fun r -> r.content)
  |> Codec_util.opt_nullable "ttl" Jsont.int ~enc:(fun r -> r.ttl)
  |> Codec_util.opt_nullable "proxied" Jsont.bool ~enc:(fun r -> r.proxied)
  |> Codec_util.opt_nullable "priority" Jsont.int ~enc:(fun r -> r.priority)
  |> Codec_util.opt_nullable "comment" Jsont.string ~enc:(fun r -> r.comment)
  |> Codec_util.opt_nullable "tags" (Jsont.list Jsont.string) ~enc:(fun r ->
      r.tags)
  |> Jsont.Object.finish

type patch_input = {
  p_type : record_type option;
  p_name : string option;
  p_content : string option;
  p_ttl : int option;
  p_proxied : bool option;
  p_priority : int option;
  p_comment : string option;
  p_tags : string list option;
}

let patch_input_jsont =
  let make p_type p_name p_content p_ttl p_proxied p_priority p_comment p_tags =
    {
      p_type;
      p_name;
      p_content;
      p_ttl;
      p_proxied;
      p_priority;
      p_comment;
      p_tags;
    }
  in
  Jsont.Object.map ~kind:"DnsRecordPatch" make
  |> Codec_util.opt_nullable "type" record_type_jsont ~enc:(fun p -> p.p_type)
  |> Codec_util.opt_nullable "name" Jsont.string ~enc:(fun p -> p.p_name)
  |> Codec_util.opt_nullable "content" Jsont.string ~enc:(fun p -> p.p_content)
  |> Codec_util.opt_nullable "ttl" Jsont.int ~enc:(fun p -> p.p_ttl)
  |> Codec_util.opt_nullable "proxied" Jsont.bool ~enc:(fun p -> p.p_proxied)
  |> Codec_util.opt_nullable "priority" Jsont.int ~enc:(fun p -> p.p_priority)
  |> Codec_util.opt_nullable "comment" Jsont.string ~enc:(fun p -> p.p_comment)
  |> Codec_util.opt_nullable "tags" (Jsont.list Jsont.string) ~enc:(fun p ->
      p.p_tags)
  |> Jsont.Object.finish

let make_input ~record_type ~name ~content ?ttl ?proxied ?priority ?comment
    ?tags () =
  { record_type; name; content; ttl; proxied; priority; comment; tags }

let base_path zone_id =
  Printf.sprintf "/zones/%s/dns_records" (Codec_util.encode_segment zone_id)

let item_path zone_id record_id =
  Printf.sprintf "/zones/%s/dns_records/%s"
    (Codec_util.encode_segment zone_id)
    (Codec_util.encode_segment record_id)

let list ~zone_id ?record_type ?name ?content ?proxied ?page ?per_page () =
  let query =
    []
    |> Codec_util.add_opt_int "per_page" per_page
    |> Codec_util.add_opt_int "page" page
    |> Codec_util.add_opt_bool "proxied" proxied
    |> Codec_util.add_opt "content" content
    |> Codec_util.add_opt "name" name
    |> Codec_util.add_opt "type" (Option.map record_type_to_string record_type)
  in
  Request.make_page ~meth:`GET ~path:(base_path zone_id) ~query record_jsont

let get ~zone_id ~record_id =
  Request.make_json ~meth:`GET ~path:(item_path zone_id record_id) record_jsont

let create ~zone_id input =
  let body = Request.json_body record_input_jsont input in
  Request.make_json ~meth:`POST ~path:(base_path zone_id) ~body record_jsont

let update ~zone_id ~record_id input =
  let body = Request.json_body record_input_jsont input in
  Request.make_json ~meth:`PUT
    ~path:(item_path zone_id record_id)
    ~body record_jsont

let patch ~zone_id ~record_id ?record_type ?name ?content ?ttl ?proxied
    ?priority ?comment ?tags () =
  let payload =
    {
      p_type = record_type;
      p_name = name;
      p_content = content;
      p_ttl = ttl;
      p_proxied = proxied;
      p_priority = priority;
      p_comment = comment;
      p_tags = tags;
    }
  in
  let body = Request.json_body patch_input_jsont payload in
  Request.make_json ~meth:`PATCH
    ~path:(item_path zone_id record_id)
    ~body record_jsont

let delete ~zone_id ~record_id =
  Request.make_json ~meth:`DELETE
    ~path:(item_path zone_id record_id)
    Codec_util.id_result_jsont
