type database = {
  uuid : string;
  name : string;
  version : string option;
  num_tables : int option;
  file_size : int option;
  created_at : string option;
}

type query_meta = {
  changed_db : bool option;
  changes : int option;
  duration : float option;
  last_row_id : int option;
  rows_read : int option;
  rows_written : int option;
  size_after : int option;
}

type query_result = {
  success : bool;
  results : Jsont.json list;
  meta : query_meta option;
}

let database_jsont =
  let make uuid name version num_tables file_size created_at =
    { uuid; name; version; num_tables; file_size; created_at }
  in
  Jsont.Object.map ~kind:"D1Database" make
  |> Jsont.Object.mem "uuid" Jsont.string ~enc:(fun d -> d.uuid)
  |> Jsont.Object.mem "name" Jsont.string ~enc:(fun d -> d.name)
  |> Codec_util.opt_nullable "version" Jsont.string ~enc:(fun d -> d.version)
  |> Codec_util.opt_nullable "num_tables" Jsont.int ~enc:(fun d -> d.num_tables)
  |> Codec_util.opt_nullable "file_size" Jsont.int ~enc:(fun d -> d.file_size)
  |> Codec_util.opt_nullable "created_at" Jsont.string ~enc:(fun d ->
      d.created_at)
  |> Jsont.Object.finish

let query_meta_jsont =
  let make changed_db changes duration last_row_id rows_read rows_written
      size_after =
    {
      changed_db;
      changes;
      duration;
      last_row_id;
      rows_read;
      rows_written;
      size_after;
    }
  in
  Jsont.Object.map ~kind:"D1QueryMeta" make
  |> Codec_util.opt_nullable "changed_db" Jsont.bool ~enc:(fun m ->
      m.changed_db)
  |> Codec_util.opt_nullable "changes" Jsont.int ~enc:(fun m -> m.changes)
  |> Codec_util.opt_nullable "duration" Jsont.number ~enc:(fun m -> m.duration)
  |> Codec_util.opt_nullable "last_row_id" Jsont.int ~enc:(fun m ->
      m.last_row_id)
  |> Codec_util.opt_nullable "rows_read" Jsont.int ~enc:(fun m -> m.rows_read)
  |> Codec_util.opt_nullable "rows_written" Jsont.int ~enc:(fun m ->
      m.rows_written)
  |> Codec_util.opt_nullable "size_after" Jsont.int ~enc:(fun m -> m.size_after)
  |> Jsont.Object.finish

let query_result_jsont =
  let make success results meta = { success; results; meta } in
  Jsont.Object.map ~kind:"D1QueryResult" make
  |> Jsont.Object.mem "success" Jsont.bool ~dec_absent:true ~enc:(fun r ->
      r.success)
  |> Jsont.Object.mem "results" (Jsont.list Jsont.json) ~dec_absent:[]
       ~enc:(fun r -> r.results)
  |> Codec_util.opt_nullable "meta" query_meta_jsont ~enc:(fun r -> r.meta)
  |> Jsont.Object.finish

type create_db_body = {
  db_name : string;
  primary_location_hint : string option;
}

let create_db_body_jsont =
  let make db_name primary_location_hint = { db_name; primary_location_hint } in
  Jsont.Object.map ~kind:"CreateD1Database" make
  |> Jsont.Object.mem "name" Jsont.string ~enc:(fun b -> b.db_name)
  |> Codec_util.opt_nullable "primary_location_hint" Jsont.string ~enc:(fun b ->
      b.primary_location_hint)
  |> Jsont.Object.finish

type query_body = { sql : string; params : Jsont.json list option }

let query_body_jsont =
  let make sql params = { sql; params } in
  Jsont.Object.map ~kind:"D1QueryBody" make
  |> Jsont.Object.mem "sql" Jsont.string ~enc:(fun b -> b.sql)
  |> Codec_util.opt_nullable "params" (Jsont.list Jsont.json) ~enc:(fun b ->
      b.params)
  |> Jsont.Object.finish

let base_path account_id =
  Printf.sprintf "/accounts/%s/d1/database"
    (Codec_util.encode_segment account_id)

let db_path account_id database_id =
  Printf.sprintf "%s/%s" (base_path account_id)
    (Codec_util.encode_segment database_id)

let list_databases ~account_id ?name ?page ?per_page () =
  let query =
    []
    |> Codec_util.add_opt_int "per_page" per_page
    |> Codec_util.add_opt_int "page" page
    |> Codec_util.add_opt "name" name
  in
  Request.make_page ~meth:`GET ~path:(base_path account_id) ~query
    database_jsont

let get_database ~account_id ~database_id =
  Request.make_json ~meth:`GET
    ~path:(db_path account_id database_id)
    database_jsont

let create_database ~account_id ~name ?primary_location_hint () =
  let body =
    Request.json_body create_db_body_jsont
      { db_name = name; primary_location_hint }
  in
  Request.make_json ~meth:`POST ~path:(base_path account_id) ~body
    database_jsont

let delete_database ~account_id ~database_id =
  Request.make_unit ~meth:`DELETE ~path:(db_path account_id database_id) ()

let query ~account_id ~database_id ~sql ?params () =
  let path = db_path account_id database_id ^ "/query" in
  let body = Request.json_body query_body_jsont { sql; params } in
  Request.make_json ~meth:`POST ~path ~body (Jsont.list query_result_jsont)
