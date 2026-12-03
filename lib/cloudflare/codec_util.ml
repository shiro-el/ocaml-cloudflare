(** Shared [jsont] combinators and URL encoding helpers for internal use. *)

let opt_nullable name codec ~enc map =
  Jsont.Object.mem name (Jsont.option codec) ~dec_absent:None
    ~enc_omit:Option.is_none ~enc map

let id_result_jsont =
  Jsont.Object.map ~kind:"IdResult" Fun.id
  |> Jsont.Object.mem "id" Jsont.string ~enc:Fun.id
  |> Jsont.Object.finish

(** Percent-encodes a single URI path segment, including ['/'] and ['?'] and
    ['#']. *)
let encode_segment s =
  let buf = Buffer.create (String.length s) in
  String.iter
    (fun c ->
      match c with
      | 'A' .. 'Z' | 'a' .. 'z' | '0' .. '9' | '-' | '_' | '.' | '~' ->
          Buffer.add_char buf c
      | _ -> Printf.bprintf buf "%%%02X" (Char.code c))
    s;
  Buffer.contents buf

let add_opt key value acc =
  match value with None -> acc | Some v -> (key, v) :: acc

let add_opt_int key value acc =
  match value with None -> acc | Some v -> (key, Int.to_string v) :: acc

let add_opt_bool key value acc =
  match value with None -> acc | Some v -> (key, Bool.to_string v) :: acc
