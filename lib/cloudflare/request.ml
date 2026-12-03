type meth = [ `GET | `POST | `PUT | `PATCH | `DELETE ]

type body =
  | Empty
  | Json of string
  | Raw of { content_type : string; content : string }
  | Encode_error of string

type raw_response = {
  status : int;
  headers : (string * string) list;
  body : string;
}

type 'a t = {
  meth : meth;
  path : string;
  query : (string * string) list;
  headers : (string * string) list;
  body : body;
  decode : raw_response -> ('a, Error.t) result;
}

let default_base_url = "https://api.cloudflare.com/client/v4"

let strip_trailing_slash s =
  let len = String.length s in
  if len > 0 && s.[len - 1] = '/' then String.sub s 0 (len - 1) else s

let ensure_leading_slash s =
  if String.length s > 0 && s.[0] = '/' then s else "/" ^ s

let to_uri ?(base_url = default_base_url) req =
  let base = strip_trailing_slash base_url in
  let path = ensure_leading_slash req.path in
  let uri = Uri.of_string (base ^ path) in
  match req.query with
  | [] -> uri
  | params ->
      let q = List.map (fun (k, v) -> (k, [ v ])) params in
      Uri.with_query uri q

let has_header name headers =
  let target = String.lowercase_ascii name in
  List.exists (fun (k, _) -> String.lowercase_ascii k = target) headers

let find_header name headers =
  let target = String.lowercase_ascii name in
  List.find_map
    (fun (k, v) -> if String.lowercase_ascii k = target then Some v else None)
    headers

let headers_for ~auth req =
  let base = Auth.headers auth @ req.headers in
  let with_ct =
    if has_header "content-type" base then base
    else
      match req.body with
      | Empty | Encode_error _ -> base
      | Json _ -> ("Content-Type", "application/json") :: base
      | Raw { content_type; _ } -> ("Content-Type", content_type) :: base
  in
  if has_header "accept" with_ct then with_ct
  else ("Accept", "application/json") :: with_ct

let json_body codec value =
  match Jsont_bytesrw.encode_string ~format:Jsont.Minify codec value with
  | Ok s -> Json s
  | Error msg -> Encode_error msg

let make_json ~meth ~path ?(query = []) ?(headers = []) ?(body = Empty) codec =
  {
    meth;
    path;
    query;
    headers;
    body;
    decode = (fun resp -> Envelope.decode ~status:resp.status codec resp.body);
  }

let make_unit ~meth ~path ?(query = []) ?(headers = []) ?(body = Empty) () =
  {
    meth;
    path;
    query;
    headers;
    body;
    decode = (fun resp -> Envelope.decode_unit ~status:resp.status resp.body);
  }

let make_page ~meth ~path ?(query = []) ?(headers = []) item_codec =
  {
    meth;
    path;
    query;
    headers;
    body = Empty;
    decode =
      (fun resp ->
        Envelope.decode_page ~status:resp.status item_codec resp.body);
  }

let make_raw ~meth ~path ?(query = []) ?(headers = []) ?(body = Empty) decode =
  { meth; path; query; headers; body; decode }
