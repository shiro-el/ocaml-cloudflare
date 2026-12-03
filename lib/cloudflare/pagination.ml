type result_info = {
  page : int option;
  per_page : int option;
  count : int option;
  total_count : int option;
  total_pages : int option;
  cursor : string option;
}

type 'a page = { result : 'a list; result_info : result_info option }

let opt_nullable name codec ~enc map =
  Jsont.Object.mem name (Jsont.option codec) ~dec_absent:None
    ~enc_omit:Option.is_none ~enc map

let result_info_jsont =
  let make page per_page count total_count total_pages cursor =
    { page; per_page; count; total_count; total_pages; cursor }
  in
  Jsont.Object.map ~kind:"ResultInfo" make
  |> opt_nullable "page" Jsont.int ~enc:(fun r -> r.page)
  |> opt_nullable "per_page" Jsont.int ~enc:(fun r -> r.per_page)
  |> opt_nullable "count" Jsont.int ~enc:(fun r -> r.count)
  |> opt_nullable "total_count" Jsont.int ~enc:(fun r -> r.total_count)
  |> opt_nullable "total_pages" Jsont.int ~enc:(fun r -> r.total_pages)
  |> opt_nullable "cursor" Jsont.string ~enc:(fun r -> r.cursor)
  |> Jsont.Object.finish

let next_page info =
  match (info.page, info.total_pages) with
  | Some p, Some total when p < total -> Some (p + 1)
  | _ -> None

let next_cursor info =
  match info.cursor with Some c when String.length c > 0 -> Some c | _ -> None
