(** Cloudflare Zones API ([/zones]). *)

type status =
  | Active
  | Pending
  | Initializing
  | Moved
  | Deleted
  | Deactivated
  | Unknown of string

type zone_type = Full | Partial | Secondary | Unknown_type of string
type account_ref = { id : string; name : string option }

type zone = {
  id : string;
  name : string;
  status : status;
  paused : bool;
  zone_type : zone_type;
  name_servers : string list;
  account : account_ref option;
  created_on : string option;
  modified_on : string option;
}

val status_to_string : status -> string
val status_of_string : string -> status
val zone_type_to_string : zone_type -> string
val zone_type_of_string : string -> zone_type
val zone_jsont : zone Jsont.t

val list :
  ?name:string ->
  ?status:status ->
  ?account_id:string ->
  ?page:int ->
  ?per_page:int ->
  unit ->
  zone Pagination.page Request.t
(** [list ()] builds a [GET /zones] request. *)

val get : zone_id:string -> zone Request.t
(** [get ~zone_id] builds a [GET /zones/{zone_id}] request. *)

val create :
  name:string ->
  account_id:string ->
  ?zone_type:zone_type ->
  ?jump_start:bool ->
  unit ->
  zone Request.t
(** [create ~name ~account_id ()] builds a [POST /zones] request. *)

val delete : zone_id:string -> string Request.t
(** [delete ~zone_id] builds a [DELETE /zones/{zone_id}] request returning the
    deleted zone identifier. *)

val purge_cache :
  zone_id:string ->
  ?purge_everything:bool ->
  ?files:string list ->
  ?tags:string list ->
  ?hosts:string list ->
  ?prefixes:string list ->
  unit ->
  string Request.t
(** [purge_cache ~zone_id ()] builds a [POST /zones/{zone_id}/purge_cache]
    request returning the purged zone identifier. *)
