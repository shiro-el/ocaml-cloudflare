type api_error = { code : int; message : string; error_chain : api_error list }

type t =
  | Api of { status : int; errors : api_error list; messages : api_error list }
  | Http of { status : int; body : string }
  | Decode of { message : string; body : string }
  | Encode of string
  | Transport of string

let rec api_error_jsont_lazy =
  lazy
    (let make code message error_chain = { code; message; error_chain } in
     Jsont.Object.map ~kind:"CloudflareErrorItem" make
     |> Jsont.Object.mem "code" Jsont.int ~dec_absent:0 ~enc:(fun e -> e.code)
     |> Jsont.Object.mem "message" Jsont.string ~dec_absent:"" ~enc:(fun e ->
         e.message)
     |> Jsont.Object.mem "error_chain"
          (Jsont.list (Jsont.rec' api_error_jsont_lazy))
          ~dec_absent:[]
          ~enc_omit:(fun l -> l = [])
          ~enc:(fun e -> e.error_chain)
     |> Jsont.Object.finish)

let api_error_jsont = Jsont.rec' api_error_jsont_lazy
let is_retryable_status status = status = 429 || (status >= 500 && status <= 504)

let is_retryable = function
  | Api { status; _ } -> is_retryable_status status
  | Http { status; _ } -> is_retryable_status status
  | Transport _ -> true
  | Decode _ | Encode _ -> false

let rec pp_api_error ppf e =
  Format.fprintf ppf "[%d] %s" e.code e.message;
  match e.error_chain with
  | [] -> ()
  | chain ->
      Format.fprintf ppf " (caused by: %a)"
        (Format.pp_print_list
           ~pp_sep:(fun ppf () -> Format.pp_print_string ppf "; ")
           pp_api_error)
        chain

let pp ppf = function
  | Api { status; errors; _ } ->
      Format.fprintf ppf "Cloudflare API error (HTTP %d): %a" status
        (Format.pp_print_list
           ~pp_sep:(fun ppf () -> Format.pp_print_string ppf ", ")
           pp_api_error)
        errors
  | Http { status; body } ->
      let snippet =
        if String.length body > 200 then String.sub body 0 200 ^ "..." else body
      in
      Format.fprintf ppf "HTTP error %d: %s" status snippet
  | Decode { message; _ } -> Format.fprintf ppf "JSON decode error: %s" message
  | Encode message -> Format.fprintf ppf "JSON encode error: %s" message
  | Transport message -> Format.fprintf ppf "Transport error: %s" message

let to_string err = Format.asprintf "%a" pp err
