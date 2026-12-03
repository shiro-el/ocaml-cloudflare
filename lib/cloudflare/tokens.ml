type status = Active | Disabled | Expired | Unknown of string

type verify_result = {
  id : string;
  status : status;
  not_before : string option;
  expires_on : string option;
}

type token = {
  id : string;
  name : string;
  status : status;
  issued_on : string option;
  modified_on : string option;
  not_before : string option;
  expires_on : string option;
  last_used_on : string option;
}

let status_to_string = function
  | Active -> "active"
  | Disabled -> "disabled"
  | Expired -> "expired"
  | Unknown s -> s

let status_of_string = function
  | "active" -> Active
  | "disabled" -> Disabled
  | "expired" -> Expired
  | s -> Unknown s

let status_jsont =
  Jsont.map ~kind:"TokenStatus" ~dec:status_of_string ~enc:status_to_string
    Jsont.string

let verify_result_jsont =
  let make id status not_before expires_on : verify_result =
    { id; status; not_before; expires_on }
  in
  Jsont.Object.map ~kind:"TokenVerifyResult" make
  |> Jsont.Object.mem "id" Jsont.string ~enc:(fun (v : verify_result) -> v.id)
  |> Jsont.Object.mem "status" status_jsont ~enc:(fun (v : verify_result) ->
      v.status)
  |> Codec_util.opt_nullable "not_before" Jsont.string
       ~enc:(fun (v : verify_result) -> v.not_before)
  |> Codec_util.opt_nullable "expires_on" Jsont.string
       ~enc:(fun (v : verify_result) -> v.expires_on)
  |> Jsont.Object.finish

let token_jsont =
  let make id name status issued_on modified_on not_before expires_on
      last_used_on : token =
    {
      id;
      name;
      status;
      issued_on;
      modified_on;
      not_before;
      expires_on;
      last_used_on;
    }
  in
  Jsont.Object.map ~kind:"ApiToken" make
  |> Jsont.Object.mem "id" Jsont.string ~enc:(fun (t : token) -> t.id)
  |> Jsont.Object.mem "name" Jsont.string ~enc:(fun (t : token) -> t.name)
  |> Jsont.Object.mem "status" status_jsont ~dec_absent:(Unknown "")
       ~enc:(fun (t : token) -> t.status)
  |> Codec_util.opt_nullable "issued_on" Jsont.string ~enc:(fun (t : token) ->
      t.issued_on)
  |> Codec_util.opt_nullable "modified_on" Jsont.string ~enc:(fun (t : token) ->
      t.modified_on)
  |> Codec_util.opt_nullable "not_before" Jsont.string ~enc:(fun (t : token) ->
      t.not_before)
  |> Codec_util.opt_nullable "expires_on" Jsont.string ~enc:(fun (t : token) ->
      t.expires_on)
  |> Codec_util.opt_nullable "last_used_on" Jsont.string
       ~enc:(fun (t : token) -> t.last_used_on)
  |> Jsont.Object.finish

let verify () =
  Request.make_json ~meth:`GET ~path:"/user/tokens/verify" verify_result_jsont

let list ?page ?per_page () =
  let query =
    []
    |> Codec_util.add_opt_int "per_page" per_page
    |> Codec_util.add_opt_int "page" page
  in
  Request.make_page ~meth:`GET ~path:"/user/tokens" ~query token_jsont

let get ~token_id =
  let path =
    Printf.sprintf "/user/tokens/%s" (Codec_util.encode_segment token_id)
  in
  Request.make_json ~meth:`GET ~path token_jsont

let delete ~token_id =
  let path =
    Printf.sprintf "/user/tokens/%s" (Codec_util.encode_segment token_id)
  in
  Request.make_json ~meth:`DELETE ~path Codec_util.id_result_jsont
