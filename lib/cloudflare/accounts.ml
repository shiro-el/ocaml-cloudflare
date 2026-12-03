type settings = {
  enforce_twofactor : bool option;
  use_account_custom_ns_by_default : bool option;
}

type account = {
  id : string;
  name : string;
  account_type : string option;
  created_on : string option;
  settings : settings option;
}

let settings_jsont =
  let make enforce_twofactor use_account_custom_ns_by_default =
    { enforce_twofactor; use_account_custom_ns_by_default }
  in
  Jsont.Object.map ~kind:"AccountSettings" make
  |> Codec_util.opt_nullable "enforce_twofactor" Jsont.bool ~enc:(fun s ->
      s.enforce_twofactor)
  |> Codec_util.opt_nullable "use_account_custom_ns_by_default" Jsont.bool
       ~enc:(fun s -> s.use_account_custom_ns_by_default)
  |> Jsont.Object.finish

let account_jsont =
  let make id name account_type created_on settings =
    { id; name; account_type; created_on; settings }
  in
  Jsont.Object.map ~kind:"Account" make
  |> Jsont.Object.mem "id" Jsont.string ~enc:(fun a -> a.id)
  |> Jsont.Object.mem "name" Jsont.string ~enc:(fun a -> a.name)
  |> Codec_util.opt_nullable "type" Jsont.string ~enc:(fun a -> a.account_type)
  |> Codec_util.opt_nullable "created_on" Jsont.string ~enc:(fun a ->
      a.created_on)
  |> Codec_util.opt_nullable "settings" settings_jsont ~enc:(fun a ->
      a.settings)
  |> Jsont.Object.finish

let list ?name ?page ?per_page () =
  let query =
    []
    |> Codec_util.add_opt_int "per_page" per_page
    |> Codec_util.add_opt_int "page" page
    |> Codec_util.add_opt "name" name
  in
  Request.make_page ~meth:`GET ~path:"/accounts" ~query account_jsont

let get ~account_id =
  let path =
    Printf.sprintf "/accounts/%s" (Codec_util.encode_segment account_id)
  in
  Request.make_json ~meth:`GET ~path account_jsont
