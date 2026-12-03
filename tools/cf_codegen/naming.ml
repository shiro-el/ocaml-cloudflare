(** OCaml identifier sanitization and naming helpers for OpenAPI codegen. *)

let ocaml_keywords =
  [
    "and";
    "as";
    "assert";
    "asr";
    "begin";
    "class";
    "constraint";
    "do";
    "done";
    "downto";
    "else";
    "end";
    "exception";
    "external";
    "false";
    "for";
    "fun";
    "function";
    "functor";
    "if";
    "in";
    "include";
    "inherit";
    "initializer";
    "land";
    "lazy";
    "let";
    "lor";
    "lsl";
    "lsr";
    "lxor";
    "match";
    "method";
    "mod";
    "module";
    "mutable";
    "new";
    "nonrec";
    "object";
    "of";
    "open";
    "or";
    "private";
    "rec";
    "sig";
    "struct";
    "then";
    "to";
    "true";
    "try";
    "type";
    "val";
    "virtual";
    "when";
    "while";
    "with";
  ]

let reserved_type_names =
  [ "int"; "string"; "bool"; "float"; "unit"; "list"; "option"; "result"; "t" ]

let is_keyword s = List.mem s ocaml_keywords

let to_snake_raw s =
  let buf = Buffer.create (String.length s + 4) in
  let prev_underscore = ref true in
  String.iteri
    (fun i c ->
      match c with
      | 'a' .. 'z' | '0' .. '9' ->
          Buffer.add_char buf c;
          prev_underscore := false
      | 'A' .. 'Z' ->
          if i > 0 && not !prev_underscore then Buffer.add_char buf '_';
          Buffer.add_char buf (Char.lowercase_ascii c);
          prev_underscore := false
      | _ ->
          if not !prev_underscore then (
            Buffer.add_char buf '_';
            prev_underscore := true))
    s;
  let res = Buffer.contents buf in
  let len = String.length res in
  let res =
    if len > 0 && res.[len - 1] = '_' then String.sub res 0 (len - 1) else res
  in
  if res = "" then "item"
  else if res.[0] >= '0' && res.[0] <= '9' then "n_" ^ res
  else res

let ident s =
  let base = to_snake_raw s in
  if is_keyword base then base ^ "_" else base

let type_ident s =
  let base = to_snake_raw s in
  if is_keyword base || List.mem base reserved_type_names then base ^ "_t"
  else base

let escape_odoc s =
  let buf = Buffer.create (String.length s) in
  String.iter
    (function
      | '\n' | '\r' -> Buffer.add_char buf ' '
      | '(' -> Buffer.add_string buf "\\("
      | ')' -> Buffer.add_string buf "\\)"
      | '[' -> Buffer.add_string buf "\\["
      | ']' -> Buffer.add_string buf "\\]"
      | '{' -> Buffer.add_string buf "\\{"
      | '}' -> Buffer.add_string buf "\\}"
      | '@' -> Buffer.add_string buf "\\@"
      | '*' -> Buffer.add_string buf "\\*"
      | c -> Buffer.add_char buf c)
    s;
  String.trim (Buffer.contents buf)
