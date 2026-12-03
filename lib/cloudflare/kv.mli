(** Cloudflare Workers KV API ([/accounts/{account_id}/storage/kv]). *)

type namespace = {
  id : string;
  title : string;
  supports_url_encoding : bool option;
}

type key_info = {
  name : string;
  expiration : int option;
  metadata : Jsont.json option;
}

val namespace_jsont : namespace Jsont.t
val key_info_jsont : key_info Jsont.t

val list_namespaces :
  account_id:string ->
  ?page:int ->
  ?per_page:int ->
  unit ->
  namespace Pagination.page Request.t

val create_namespace : account_id:string -> title:string -> namespace Request.t

val delete_namespace :
  account_id:string -> namespace_id:string -> unit Request.t

val list_keys :
  account_id:string ->
  namespace_id:string ->
  ?prefix:string ->
  ?limit:int ->
  ?cursor:string ->
  unit ->
  key_info Pagination.page Request.t

val get_value :
  account_id:string -> namespace_id:string -> key:string -> string Request.t
(** [get_value ~account_id ~namespace_id ~key] reads the raw value stored at
    [key]. Special characters in [key] (including ['/']) are automatically
    percent-encoded. *)

val put_value :
  account_id:string ->
  namespace_id:string ->
  key:string ->
  ?expiration:int ->
  ?expiration_ttl:int ->
  ?content_type:string ->
  string ->
  unit Request.t
(** [put_value ~account_id ~namespace_id ~key value] writes a raw string/bytes
    value to [key]. [content_type] defaults to ["application/octet-stream"]. *)

val delete_value :
  account_id:string -> namespace_id:string -> key:string -> unit Request.t
