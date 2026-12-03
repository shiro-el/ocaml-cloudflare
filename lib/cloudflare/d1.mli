(** Cloudflare D1 SQLite API ([/accounts/{account_id}/d1/database]). *)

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

val database_jsont : database Jsont.t
val query_meta_jsont : query_meta Jsont.t
val query_result_jsont : query_result Jsont.t

val list_databases :
  account_id:string ->
  ?name:string ->
  ?page:int ->
  ?per_page:int ->
  unit ->
  database Pagination.page Request.t

val get_database : account_id:string -> database_id:string -> database Request.t

val create_database :
  account_id:string ->
  name:string ->
  ?primary_location_hint:string ->
  unit ->
  database Request.t

val delete_database : account_id:string -> database_id:string -> unit Request.t

val query :
  account_id:string ->
  database_id:string ->
  sql:string ->
  ?params:Jsont.json list ->
  unit ->
  query_result list Request.t
(** [query ~account_id ~database_id ~sql ?params ()] executes a SQL query
    against a D1 database. Use [Jsont.Json.string], [Jsont.Json.int], etc. to
    construct bound [params]. *)
