open Cloudflare

let () =
  let token =
    match Sys.getenv_opt "CLOUDFLARE_API_TOKEN" with
    | Some t when String.trim t <> "" -> String.trim t
    | _ ->
        prerr_endline
          "Set CLOUDFLARE_API_TOKEN to run the live Cloudflare smoke check.";
        exit 2
  in
  Eio_main.run @@ fun env ->
  let client = Cloudflare_eio.create ~env (Auth.api_token token) in
  (match Cloudflare_eio.call client (Tokens.verify ()) with
  | Ok res ->
      Printf.printf "Token OK: id=%s status=%s\n%!" res.id
        (Tokens.status_to_string res.status)
  | Error err ->
      Printf.eprintf "Token verify failed: %s\n%!" (Error.to_string err);
      exit 1);
  (match Cloudflare_eio.call client (Accounts.list ~per_page:10 ()) with
  | Ok page ->
      Printf.printf "Accounts (%d):\n%!" (List.length page.result);
      List.iter
        (fun (a : Accounts.account) ->
          Printf.printf "  - %s (%s)\n%!" a.name a.id)
        page.result
  | Error err ->
      Printf.eprintf "Accounts.list skipped/failed: %s\n%!"
        (Error.to_string err));
  match Cloudflare_eio.call client (Zones.list ~per_page:10 ()) with
  | Ok page ->
      Printf.printf "Zones (%d):\n%!" (List.length page.result);
      List.iter
        (fun (z : Zones.zone) ->
          Printf.printf "  - %s (%s) [%s]\n%!" z.name z.id
            (Zones.status_to_string z.status))
        page.result
  | Error err ->
      Printf.eprintf "Zones.list skipped/failed: %s\n%!" (Error.to_string err)
