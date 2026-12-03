open Cloudflare

let with_mock_server ~env handler f =
  Eio.Switch.run @@ fun sw ->
  let net = Eio.Stdenv.net env in
  let sock =
    Eio.Net.listen ~reuse_addr:true ~backlog:16 ~sw net
      (`Tcp (Eio.Net.Ipaddr.V4.loopback, 0))
  in
  let port =
    match Eio.Net.listening_addr sock with
    | `Tcp (_, port) -> port
    | _ -> failwith "expected TCP listening socket"
  in
  let stop, wake_stop = Eio.Promise.create () in
  let server =
    Cohttp_eio.Server.make
      ~callback:(fun _conn req body ->
        let body_str =
          Eio.Buf_read.(parse_exn take_all) body ~max_size:max_int
        in
        let status, headers, resp_body = handler req body_str in
        let headers = Http.Header.of_list headers in
        Cohttp_eio.Server.respond ~headers ~status
          ~body:(Cohttp_eio.Body.of_string resp_body)
          ())
      ()
  in
  Eio.Fiber.fork ~sw (fun () ->
      Cohttp_eio.Server.run ~stop
        ~on_error:(function
          | Eio.Cancel.Cancelled _ as exn -> raise exn | _ -> ())
        sock server);
  let base_url = Printf.sprintf "http://127.0.0.1:%d/client/v4" port in
  Fun.protect
    ~finally:(fun () -> Eio.Promise.resolve wake_stop ())
    (fun () -> f base_url)

let test_auth_headers () =
  Eio_main.run @@ fun env ->
  let seen_auth = ref [] in
  let handler req _body =
    let hdrs = Http.Request.headers req in
    seen_auth :=
      ( Http.Header.get hdrs "authorization",
        Http.Header.get hdrs "x-auth-email",
        Http.Header.get hdrs "x-auth-key" )
      :: !seen_auth;
    ( `OK,
      [ ("content-type", "application/json") ],
      {|{"success":true,"errors":[],"messages":[],"result":{"id":"z1","name":"example.com","status":"active","paused":false,"type":"full","name_servers":[]}}|}
    )
  in
  with_mock_server ~env handler @@ fun base_url ->
  let c1 =
    Cloudflare_eio.create ~base_url ~retry:Retry.none ~env
      (Auth.api_token "tok_secret")
  in
  let c2 =
    Cloudflare_eio.create ~base_url ~retry:Retry.none ~env
      (Auth.api_key ~email:"dev@example.com" ~key:"global_key")
  in
  (match Cloudflare_eio.call c1 (Zones.get ~zone_id:"z1") with
  | Ok z -> Alcotest.(check string) "zone id" "z1" z.id
  | Error err -> Alcotest.fail (Error.to_string err));
  (match Cloudflare_eio.call c2 (Zones.get ~zone_id:"z1") with
  | Ok z -> Alcotest.(check string) "zone id" "z1" z.id
  | Error err -> Alcotest.fail (Error.to_string err));
  match List.rev !seen_auth with
  | [
   (Some "Bearer tok_secret", None, None);
   (None, Some "dev@example.com", Some "global_key");
  ] ->
      ()
  | _ -> Alcotest.fail "unexpected auth headers observed by server"

let test_retry_on_429_and_exhaust_503 () =
  Eio_main.run @@ fun env ->
  let attempts = ref 0 in
  let handler req _body =
    incr attempts;
    let uri = Http.Request.resource req |> Uri.of_string in
    match Uri.path uri with
    | "/client/v4/zones/retry-ok" ->
        if !attempts < 3 then
          ( `Too_many_requests,
            [ ("retry-after", "0"); ("content-type", "application/json") ],
            {|{"success":false,"errors":[{"code":971,"message":"Rate limited"}],"messages":[],"result":null}|}
          )
        else
          ( `OK,
            [ ("content-type", "application/json") ],
            {|{"success":true,"errors":[],"messages":[],"result":{"id":"retry-ok","name":"ok.dev","status":"active","paused":false,"type":"full","name_servers":[]}}|}
          )
    | _ ->
        ( `Service_unavailable,
          [ ("content-type", "text/plain") ],
          "upstream unavailable" )
  in
  with_mock_server ~env handler @@ fun base_url ->
  let retry =
    { Retry.max_retries = 2; base_delay_s = 0.0; max_delay_s = 0.0 }
  in
  let client =
    Cloudflare_eio.create ~base_url ~retry ~env (Auth.api_token "tok")
  in
  (match Cloudflare_eio.call client (Zones.get ~zone_id:"retry-ok") with
  | Ok z ->
      Alcotest.(check string) "recovered zone" "ok.dev" z.name;
      Alcotest.(check int) "total attempts" 3 !attempts
  | Error err -> Alcotest.fail (Error.to_string err));
  attempts := 0;
  match Cloudflare_eio.call client (Zones.get ~zone_id:"always-503") with
  | Error (Error.Http { status = 503; _ }) ->
      Alcotest.(check int) "1 initial + 2 retries" 3 !attempts
  | _ -> Alcotest.fail "expected Error.Http 503 after retry exhaustion"

let test_collect_pages_and_cursor_and_kv_roundtrip () =
  Eio_main.run @@ fun env ->
  let kv_store : (string, string) Hashtbl.t = Hashtbl.create 4 in
  let handler req body =
    let uri = Http.Request.resource req |> Uri.of_string in
    let path = Uri.path uri in
    match (Http.Request.meth req, path) with
    | `GET, "/client/v4/zones" -> (
        match Uri.get_query_param uri "page" with
        | Some "1" | None ->
            ( `OK,
              [ ("content-type", "application/json") ],
              {|{"success":true,"errors":[],"messages":[],"result":[{"id":"z1","name":"one.dev","status":"active","paused":false,"type":"full","name_servers":[]}],"result_info":{"page":1,"per_page":1,"count":1,"total_count":2,"total_pages":2}}|}
            )
        | Some "2" ->
            ( `OK,
              [ ("content-type", "application/json") ],
              {|{"success":true,"errors":[],"messages":[],"result":[{"id":"z2","name":"two.dev","status":"active","paused":false,"type":"full","name_servers":[]}],"result_info":{"page":2,"per_page":1,"count":1,"total_count":2,"total_pages":2}}|}
            )
        | _ -> (`Bad_request, [], "{}"))
    | `GET, "/client/v4/accounts/acc/storage/kv/namespaces/ns/keys" -> (
        match Uri.get_query_param uri "cursor" with
        | None ->
            ( `OK,
              [ ("content-type", "application/json") ],
              {|{"success":true,"errors":[],"messages":[],"result":[{"name":"k1"}],"result_info":{"count":1,"cursor":"cur_2"}}|}
            )
        | Some "cur_2" ->
            ( `OK,
              [ ("content-type", "application/json") ],
              {|{"success":true,"errors":[],"messages":[],"result":[{"name":"k2"}],"result_info":{"count":1,"cursor":""}}|}
            )
        | _ -> (`Bad_request, [], "{}"))
    | `PUT, p
      when String.starts_with
             ~prefix:"/client/v4/accounts/acc/storage/kv/namespaces/ns/values/"
             p ->
        Hashtbl.replace kv_store p body;
        ( `OK,
          [ ("content-type", "application/json") ],
          {|{"success":true,"errors":[],"messages":[],"result":null}|} )
    | `GET, p
      when String.starts_with
             ~prefix:"/client/v4/accounts/acc/storage/kv/namespaces/ns/values/"
             p -> (
        match Hashtbl.find_opt kv_store p with
        | Some v -> (`OK, [ ("content-type", "application/octet-stream") ], v)
        | None ->
            ( `Not_found,
              [ ("content-type", "application/json") ],
              {|{"success":false,"errors":[{"code":10009,"message":"not found"}],"messages":[],"result":null}|}
            ))
    | _ -> (`Not_found, [], "{}")
  in
  with_mock_server ~env handler @@ fun base_url ->
  let client =
    Cloudflare_eio.create ~base_url ~retry:Retry.none ~env
      (Auth.api_token "tok")
  in
  (match
     Cloudflare_eio.collect_pages client (fun ~page ->
         Zones.list ~page ~per_page:1 ())
   with
  | Ok zones ->
      Alcotest.(check (list string))
        "all zone names" [ "one.dev"; "two.dev" ]
        (List.map (fun (z : Zones.zone) -> z.name) zones)
  | Error err -> Alcotest.fail (Error.to_string err));
  (match
     Cloudflare_eio.collect_cursor client (fun ~cursor ->
         Kv.list_keys ~account_id:"acc" ~namespace_id:"ns" ?cursor ())
   with
  | Ok keys ->
      Alcotest.(check (list string))
        "all cursor keys" [ "k1"; "k2" ]
        (List.map (fun (k : Kv.key_info) -> k.name) keys)
  | Error err -> Alcotest.fail (Error.to_string err));
  let key = "folder/hello world" in
  let payload = "안녕하세요 Cloudflare Eio!" in
  (match
     Cloudflare_eio.call client
       (Kv.put_value ~account_id:"acc" ~namespace_id:"ns" ~key payload)
   with
  | Ok () -> ()
  | Error err -> Alcotest.fail (Error.to_string err));
  match
    Cloudflare_eio.call client
      (Kv.get_value ~account_id:"acc" ~namespace_id:"ns" ~key)
  with
  | Ok got -> Alcotest.(check string) "kv roundtrip" payload got
  | Error err -> Alcotest.fail (Error.to_string err)

let () =
  Alcotest.run "cloudflare-eio"
    [
      ( "transport",
        [
          Alcotest.test_case "auth headers sent" `Quick test_auth_headers;
          Alcotest.test_case "429 retry-after and 503 exhaustion" `Quick
            test_retry_on_429_and_exhaust_503;
          Alcotest.test_case "collect_pages, collect_cursor, and kv roundtrip"
            `Quick test_collect_pages_and_cursor_and_kv_roundtrip;
        ] );
    ]
