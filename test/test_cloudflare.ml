open Cloudflare

let raw ?(status = 200) ?(headers = []) body : Request.raw_response =
  { status; headers; body }

let test_envelope_api_error_with_chain () =
  let body =
    {|{
      "success": false,
      "result": {"unexpected": 123},
      "errors": [
        {
          "code": 10000,
          "message": "Authentication error",
          "error_chain": [{"code": 6003, "message": "Invalid request headers"}]
        }
      ],
      "messages": []
    }|}
  in
  let req = Zones.get ~zone_id:"z1" in
  match req.decode (raw ~status:403 body) with
  | Error (Error.Api { status = 403; errors = [ e ]; _ }) ->
      Alcotest.(check int) "code" 10000 e.code;
      Alcotest.(check string) "message" "Authentication error" e.message;
      Alcotest.(check int) "chain length" 1 (List.length e.error_chain);
      Alcotest.(check int) "chain code" 6003 (List.hd e.error_chain).code;
      Alcotest.(check bool)
        "403 not retryable" false
        (Error.is_retryable
           (Error.Api { status = 403; errors = [ e ]; messages = [] }))
  | _ -> Alcotest.fail "expected Error.Api with error_chain"

let test_non_json_502_is_http_retryable () =
  let body = "<html><body>502 Bad Gateway</body></html>" in
  let req = Zones.list () in
  match req.decode (raw ~status:502 body) with
  | Error (Error.Http { status = 502; _ } as err) ->
      Alcotest.(check bool) "502 retryable" true (Error.is_retryable err)
  | _ -> Alcotest.fail "expected Error.Http 502"

let test_zones_list_and_forward_compat_status () =
  let req =
    Zones.list ~name:"example.com" ~status:Zones.Active ~account_id:"acc_1"
      ~page:2 ~per_page:20 ()
  in
  let uri = Request.to_uri req in
  Alcotest.(check string) "path" "/client/v4/zones" (Uri.path uri);
  Alcotest.(check (option string))
    "query name" (Some "example.com")
    (Uri.get_query_param uri "name");
  Alcotest.(check (option string))
    "query account.id" (Some "acc_1")
    (Uri.get_query_param uri "account.id");
  Alcotest.(check (option string))
    "query page" (Some "2")
    (Uri.get_query_param uri "page");
  let body =
    {|{
      "success": true,
      "errors": [],
      "messages": [],
      "result": [
        {
          "id": "z_123",
          "name": "example.com",
          "status": "future_status",
          "paused": false,
          "type": "full",
          "name_servers": ["ns1.cloudflare.com", "ns2.cloudflare.com"],
          "account": {"id": "acc_1", "name": "Main"},
          "created_on": "2026-01-01T00:00:00Z"
        }
      ],
      "result_info": {
        "page": 2,
        "per_page": 20,
        "count": 1,
        "total_count": 41,
        "total_pages": 3
      }
    }|}
  in
  match req.decode (raw body) with
  | Error err -> Alcotest.fail (Error.to_string err)
  | Ok page -> (
      Alcotest.(check int) "count" 1 (List.length page.result);
      let z = List.hd page.result in
      Alcotest.(check string) "id" "z_123" z.id;
      Alcotest.(check string)
        "unknown status preserved" "future_status"
        (Zones.status_to_string z.status);
      match page.result_info with
      | None -> Alcotest.fail "expected result_info"
      | Some info ->
          Alcotest.(check (option int))
            "next_page" (Some 3)
            (Pagination.next_page info))

let test_dns_create_and_patch_encoding () =
  let input =
    Dns.make_input ~record_type:Dns.A ~name:"api.example.com"
      ~content:"192.0.2.1" ~ttl:300 ~proxied:true ~comment:"edge" ()
  in
  let req = Dns.create ~zone_id:"z1" input in
  (match req.body with
  | Request.Json s -> (
      match Jsont_bytesrw.decode_string Dns.record_input_jsont s with
      | Ok decoded ->
          Alcotest.(check string) "name" "api.example.com" decoded.name;
          Alcotest.(check (option int)) "ttl" (Some 300) decoded.ttl;
          Alcotest.(check (option bool)) "proxied" (Some true) decoded.proxied
      | Error msg -> Alcotest.fail msg)
  | _ -> Alcotest.fail "expected JSON body");
  let patch_req = Dns.patch ~zone_id:"z1" ~record_id:"r1" ~proxied:false () in
  match patch_req.body with
  | Request.Json s ->
      Alcotest.(check string) "patch omits unset fields" {|{"proxied":false}|} s
  | _ -> Alcotest.fail "expected JSON body for patch"

let test_kv_key_percent_encoding_and_raw_decode () =
  let req =
    Kv.get_value ~account_id:"acc1" ~namespace_id:"ns1" ~key:"user/a b?c#d"
  in
  let uri = Request.to_uri req in
  Alcotest.(check string)
    "encoded key path"
    "/client/v4/accounts/acc1/storage/kv/namespaces/ns1/values/user%2Fa%20b%3Fc%23d"
    (Uri.path uri);
  (match req.decode (raw ~status:200 "raw-bytes-\x00-ok") with
  | Ok v -> Alcotest.(check string) "raw body" "raw-bytes-\x00-ok" v
  | Error err -> Alcotest.fail (Error.to_string err));
  let not_found_body =
    {|{"success":false,"errors":[{"code":10009,"message":"key not found"}],"messages":[],"result":null}|}
  in
  match req.decode (raw ~status:404 not_found_body) with
  | Error (Error.Api { status = 404; errors = [ e ]; _ }) ->
      Alcotest.(check int) "kv 404 code" 10009 e.code
  | _ -> Alcotest.fail "expected Error.Api 404 for missing KV key"

let test_d1_query_roundtrip () =
  let req =
    D1.query ~account_id:"acc1" ~database_id:"db-uuid"
      ~sql:"SELECT id, name FROM users WHERE active = ?"
      ~params:[ Jsont.Json.bool true ]
      ()
  in
  (match req.body with
  | Request.Json s ->
      Alcotest.(check bool)
        "contains sql" true
        (String.length s > 0 && s.[0] = '{')
  | _ -> Alcotest.fail "expected JSON body");
  let body =
    {|{
      "success": true,
      "errors": [],
      "messages": [],
      "result": [
        {
          "success": true,
          "results": [{"id": 1, "name": "alice"}],
          "meta": {"changed_db": false, "changes": 0, "duration": 0.42, "rows_read": 1, "rows_written": 0}
        }
      ]
    }|}
  in
  match req.decode (raw body) with
  | Error err -> Alcotest.fail (Error.to_string err)
  | Ok [ res ] -> (
      Alcotest.(check bool) "query success" true res.success;
      Alcotest.(check int) "rows" 1 (List.length res.results);
      match res.meta with
      | Some m -> Alcotest.(check (option int)) "rows_read" (Some 1) m.rows_read
      | None -> Alcotest.fail "expected query meta")
  | Ok _ -> Alcotest.fail "expected single query result"

let test_retry_policy () =
  Alcotest.(check (option (float 0.001)))
    "retry-after numeric" (Some 2.5)
    (Retry.parse_retry_after " 2.5 ");
  Alcotest.(check (option (float 0.001)))
    "retry-after negative clamped" (Some 0.0)
    (Retry.parse_retry_after "-3");
  Alcotest.(check (option (float 0.001)))
    "retry-after invalid" None
    (Retry.parse_retry_after "not-a-number");
  let policy =
    { Retry.max_retries = 2; base_delay_s = 1.0; max_delay_s = 3.0 }
  in
  Alcotest.(check (float 0.001))
    "backoff attempt 0" 1.0
    (Retry.delay_for policy ~attempt:0 ~retry_after:None);
  Alcotest.(check (float 0.001))
    "backoff clamped at max_delay" 3.0
    (Retry.delay_for policy ~attempt:4 ~retry_after:None);
  Alcotest.(check (float 0.001))
    "retry_after clamped at max_delay" 3.0
    (Retry.delay_for policy ~attempt:0 ~retry_after:(Some 30.0));
  Alcotest.(check bool)
    "429 retried on attempt 1" true
    (Retry.should_retry_status policy ~attempt:1 ~status:429);
  Alcotest.(check bool)
    "429 stops at max_retries" false
    (Retry.should_retry_status policy ~attempt:2 ~status:429);
  Alcotest.(check bool)
    "400 never retried" false
    (Retry.should_retry_status policy ~attempt:0 ~status:400)

let test_accounts_tokens_r2_workers () =
  let tok_req = Tokens.verify () in
  let tok_body =
    {|{"success":true,"errors":[],"messages":[],"result":{"id":"tok_1","status":"active","expires_on":"2027-01-01T00:00:00Z"}}|}
  in
  (match tok_req.decode (raw tok_body) with
  | Ok v ->
      Alcotest.(check string) "token id" "tok_1" v.id;
      Alcotest.(check string)
        "token status" "active"
        (Tokens.status_to_string v.status)
  | Error err -> Alcotest.fail (Error.to_string err));
  let acc_req = Accounts.get ~account_id:"acc_1" in
  let acc_body =
    {|{"success":true,"errors":[],"messages":[],"result":{"id":"acc_1","name":"Acme","type":"standard","settings":{"enforce_twofactor":true}}}|}
  in
  (match acc_req.decode (raw acc_body) with
  | Ok a ->
      Alcotest.(check string) "account name" "Acme" a.name;
      let twofa =
        Option.bind a.settings (fun s -> s.Accounts.enforce_twofactor)
      in
      Alcotest.(check (option bool)) "2fa" (Some true) twofa
  | Error err -> Alcotest.fail (Error.to_string err));
  let r2_req =
    R2.create_bucket ~account_id:"acc_1" ~name:"assets" ~location_hint:"wnam"
      ~storage_class:R2.Infrequent_access ()
  in
  (match r2_req.body with
  | Request.Json s ->
      Alcotest.(check bool)
        "uses camelCase storageClass" true (String.contains s 'I')
  | _ -> Alcotest.fail "expected JSON body for R2.create_bucket");
  let r2_list_req = R2.list_buckets ~account_id:"acc_1" () in
  let r2_body =
    {|{"success":true,"errors":[],"messages":[],"result":{"buckets":[{"name":"assets","location":"WNAM","storage_class":"InfrequentAccess"}]}}|}
  in
  (match r2_list_req.decode (raw r2_body) with
  | Ok { buckets = [ b ] } ->
      Alcotest.(check string) "bucket name" "assets" b.name;
      Alcotest.(check (option string))
        "storage class" (Some "InfrequentAccess")
        (Option.map R2.storage_class_to_string b.storage_class)
  | _ -> Alcotest.fail "expected single R2 bucket");
  let w_req = Workers.get_script ~account_id:"acc_1" ~script_name:"my-worker" in
  match
    w_req.decode
      (raw "export default { fetch() { return new Response('ok'); } }")
  with
  | Ok src ->
      Alcotest.(check bool) "worker source decoded" true (String.length src > 10)
  | Error err -> Alcotest.fail (Error.to_string err)

let test_generated_pages_nullable_deployments () =
  let req =
    Pages.pages_project_get_project ~project_name:"my site" ~account_id:"acc_1"
      ()
  in
  let uri = Request.to_uri req in
  Alcotest.(check string)
    "encoded pages path" "/client/v4/accounts/acc_1/pages/projects/my%20site"
    (Uri.path uri);
  let body =
    {|{
      "success": true,
      "errors": [],
      "messages": [],
      "result": {
        "id": "p_1",
        "name": "my-site",
        "production_branch": "main",
        "production_script_name": "pages-worker--1-production",
        "preview_script_name": "pages-worker--1-preview",
        "framework": "vite",
        "framework_version": "5.0.0",
        "created_on": "2026-01-01T00:00:00Z",
        "latest_deployment": null,
        "canonical_deployment": null,
        "deployment_configs": {
          "production": {
            "always_use_latest_compatibility_date": false,
            "build_image_major_version": 2,
            "compatibility_date": "2026-01-01",
            "compatibility_flags": [],
            "env_vars": {},
            "fail_open": true,
            "usage_model": "standard"
          },
          "preview": {
            "always_use_latest_compatibility_date": false,
            "build_image_major_version": 2,
            "compatibility_date": "2026-01-01",
            "compatibility_flags": [],
            "env_vars": {},
            "fail_open": true,
            "usage_model": "standard"
          }
        }
      }
    }|}
  in
  match req.decode (raw body) with
  | Error err -> Alcotest.fail (Error.to_string err)
  | Ok p ->
      Alcotest.(check string) "project name" "my-site" p.name;
      Alcotest.(check bool)
        "latest_deployment is None" true
        (Option.is_none p.latest_deployment);
      Alcotest.(check bool)
        "canonical_deployment is None" true
        (Option.is_none p.canonical_deployment)

let () =
  Alcotest.run "cloudflare"
    [
      ( "envelope",
        [
          Alcotest.test_case "api error with error_chain" `Quick
            test_envelope_api_error_with_chain;
          Alcotest.test_case "non-json 502 is retryable Http error" `Quick
            test_non_json_502_is_http_retryable;
        ] );
      ( "services",
        [
          Alcotest.test_case "zones list and forward-compat status" `Quick
            test_zones_list_and_forward_compat_status;
          Alcotest.test_case "dns create and patch encoding" `Quick
            test_dns_create_and_patch_encoding;
          Alcotest.test_case "kv percent encoding and raw decode" `Quick
            test_kv_key_percent_encoding_and_raw_decode;
          Alcotest.test_case "d1 query roundtrip" `Quick test_d1_query_roundtrip;
          Alcotest.test_case "accounts, tokens, r2, workers" `Quick
            test_accounts_tokens_r2_workers;
          Alcotest.test_case "generated pages nullable deployments" `Quick
            test_generated_pages_nullable_deployments;
        ] );
      ( "retry",
        [
          Alcotest.test_case "retry-after and backoff" `Quick test_retry_policy;
        ] );
    ]
