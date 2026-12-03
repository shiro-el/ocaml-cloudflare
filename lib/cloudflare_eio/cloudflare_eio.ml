type t = {
  base_url : string;
  auth : Cloudflare.Auth.t;
  retry : Cloudflare.Retry.policy;
  client : Cohttp_eio.Client.t;
  sleep : float -> unit;
}

let rng_initialized = Atomic.make false

let ensure_rng () =
  if Atomic.compare_and_set rng_initialized false true then
    Mirage_crypto_rng_unix.use_default ()

let default_tls_config () =
  ensure_rng ();
  match Ca_certs.authenticator () with
  | Error (`Msg msg) -> Error msg
  | Ok authenticator -> (
      match Tls.Config.client ~authenticator () with
      | Error (`Msg msg) -> Error msg
      | Ok cfg -> Ok cfg)

let make_https_wrapper tls_config =
  let cfg_result =
    match tls_config with
    | Some cfg ->
        ensure_rng ();
        Ok cfg
    | None -> default_tls_config ()
  in
  match cfg_result with
  | Error _ -> None
  | Ok cfg ->
      Some
        (fun uri conn ->
          let host =
            Option.bind (Uri.host uri) (fun h ->
                match Domain_name.of_string h with
                | Ok dn -> Result.to_option (Domain_name.host dn)
                | Error _ -> None)
          in
          Tls_eio.client_of_flow cfg ?host conn)

let create_with ?(base_url = Cloudflare.Request.default_base_url)
    ?(retry = Cloudflare.Retry.default) ?tls_config ~net ~clock auth =
  let https = make_https_wrapper tls_config in
  let client = Cohttp_eio.Client.make ~https net in
  let sleep d = Eio.Time.sleep clock d in
  { base_url; auth; retry; client; sleep }

let create ?base_url ?retry ?tls_config ~env auth =
  create_with ?base_url ?retry ?tls_config ~net:(Eio.Stdenv.net env)
    ~clock:(Eio.Stdenv.clock env) auth

let to_cohttp_meth : Cloudflare.Request.meth -> Http.Method.t = function
  | `GET -> `GET
  | `POST -> `POST
  | `PUT -> `PUT
  | `PATCH -> `PATCH
  | `DELETE -> `DELETE

let execute_once (t : t) (req : 'a Cloudflare.Request.t) =
  match req.body with
  | Cloudflare.Request.Encode_error msg -> Error (Cloudflare.Error.Encode msg)
  | body_kind -> (
      let uri = Cloudflare.Request.to_uri ~base_url:t.base_url req in
      let headers =
        Cloudflare.Request.headers_for ~auth:t.auth req |> Http.Header.of_list
      in
      let body =
        match body_kind with
        | Empty | Encode_error _ -> None
        | Json s -> Some (Cohttp_eio.Body.of_string s)
        | Raw { content; _ } -> Some (Cohttp_eio.Body.of_string content)
      in
      let meth = to_cohttp_meth req.meth in
      try
        Eio.Switch.run @@ fun sw ->
        let resp, resp_body =
          Cohttp_eio.Client.call t.client ~sw ~headers ?body ~chunked:false meth
            uri
        in
        let status = Http.Response.status resp |> Http.Status.to_int in
        let resp_headers = Http.Response.headers resp |> Http.Header.to_list in
        let body_str =
          Eio.Buf_read.(parse_exn take_all) resp_body ~max_size:max_int
        in
        Ok
          { Cloudflare.Request.status; headers = resp_headers; body = body_str }
      with
      | Eio.Cancel.Cancelled _ as exn -> raise exn
      | exn -> Error (Cloudflare.Error.Transport (Printexc.to_string exn)))

let call (t : t) (req : 'a Cloudflare.Request.t) =
  let rec loop attempt =
    match execute_once t req with
    | Error (Cloudflare.Error.Transport _ as err) ->
        if attempt < t.retry.max_retries then (
          let delay =
            Cloudflare.Retry.delay_for t.retry ~attempt ~retry_after:None
          in
          if delay > 0.0 then t.sleep delay;
          loop (attempt + 1))
        else Error err
    | Error _ as err -> err
    | Ok raw ->
        if
          Cloudflare.Retry.should_retry_status t.retry ~attempt
            ~status:raw.status
        then (
          let retry_after =
            Cloudflare.Request.find_header "retry-after" raw.headers
            |> Option.map Cloudflare.Retry.parse_retry_after
            |> Option.join
          in
          let delay =
            Cloudflare.Retry.delay_for t.retry ~attempt ~retry_after
          in
          if delay > 0.0 then t.sleep delay;
          loop (attempt + 1))
        else req.decode raw
  in
  loop 0

let collect_pages t make_req =
  let rec loop page acc =
    match call t (make_req ~page) with
    | Error _ as err -> err
    | Ok (p : _ Cloudflare.Pagination.page) -> (
        let acc = List.rev_append p.result acc in
        match Option.bind p.result_info Cloudflare.Pagination.next_page with
        | Some next -> loop next acc
        | None -> Ok (List.rev acc))
  in
  loop 1 []

let collect_cursor t make_req =
  let rec loop cursor acc =
    match call t (make_req ~cursor) with
    | Error _ as err -> err
    | Ok (p : _ Cloudflare.Pagination.page) -> (
        let acc = List.rev_append p.result acc in
        match Option.bind p.result_info Cloudflare.Pagination.next_cursor with
        | Some next -> loop (Some next) acc
        | None -> Ok (List.rev acc))
  in
  loop None []
