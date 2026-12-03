type 'a t = {
  success : bool;
  result : 'a option;
  errors : Error.api_error list;
  messages : Error.api_error list;
  result_info : Pagination.result_info option;
}

let raw_envelope_jsont : Jsont.json t Jsont.t =
  let make success result errors messages result_info =
    { success; result; errors; messages; result_info }
  in
  Jsont.Object.map ~kind:"CloudflareEnvelope" make
  |> Jsont.Object.mem "success" Jsont.bool ~enc:(fun e -> e.success)
  |> Codec_util.opt_nullable "result" Jsont.json ~enc:(fun e -> e.result)
  |> Jsont.Object.mem "errors" (Jsont.list Error.api_error_jsont) ~dec_absent:[]
       ~enc:(fun e -> e.errors)
  |> Jsont.Object.mem "messages" (Jsont.list Error.api_error_jsont)
       ~dec_absent:[] ~enc:(fun e -> e.messages)
  |> Codec_util.opt_nullable "result_info" Pagination.result_info_jsont
       ~enc:(fun e -> e.result_info)
  |> Jsont.Object.finish

let is_success_status status = status >= 200 && status < 300

let parse_raw ~status body =
  match Jsont_bytesrw.decode_string ~locs:true raw_envelope_jsont body with
  | Error message ->
      if is_success_status status then Error (Error.Decode { message; body })
      else Error (Error.Http { status; body })
  | Ok env ->
      if (not env.success) || not (is_success_status status) then
        Error
          (Error.Api { status; errors = env.errors; messages = env.messages })
      else Ok env

let decode ~status codec body =
  match parse_raw ~status body with
  | Error _ as err -> err
  | Ok env -> (
      match env.result with
      | None ->
          Error
            (Error.Decode
               {
                 message =
                   "Cloudflare envelope succeeded with null/absent result";
                 body;
               })
      | Some json -> (
          match Jsont.Json.decode codec json with
          | Ok v -> Ok v
          | Error message -> Error (Error.Decode { message; body })))

let decode_unit ~status body =
  match parse_raw ~status body with Error _ as err -> err | Ok _ -> Ok ()

let decode_page ~status item_codec body =
  match parse_raw ~status body with
  | Error _ as err -> err
  | Ok env -> (
      match env.result with
      | None -> Ok { Pagination.result = []; result_info = env.result_info }
      | Some json -> (
          match Jsont.Json.decode (Jsont.list item_codec) json with
          | Ok result -> Ok { Pagination.result; result_info = env.result_info }
          | Error message -> Error (Error.Decode { message; body })))
