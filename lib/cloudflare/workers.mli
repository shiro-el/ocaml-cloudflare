(** Cloudflare Workers Scripts & Subdomain API
    ([/accounts/{account_id}/workers]). *)

type script = {
  id : string;
  etag : string option;
  handlers : string list;
  usage_model : string option;
  compatibility_date : string option;
  created_on : string option;
  modified_on : string option;
}

type subdomain = { subdomain : string }

val script_jsont : script Jsont.t
val subdomain_jsont : subdomain Jsont.t

val list_scripts : account_id:string -> unit -> script Pagination.page Request.t
(** [list_scripts ~account_id ()] lists deployed Worker scripts. *)

val get_script : account_id:string -> script_name:string -> string Request.t
(** [get_script ~account_id ~script_name] downloads the raw JavaScript source of
    a Worker script. *)

val upload_script :
  account_id:string ->
  script_name:string ->
  ?content_type:string ->
  string ->
  script Request.t
(** [upload_script ~account_id ~script_name source] uploads a single-file Worker
    script (default [content_type = "application/javascript"]). *)

val delete_script :
  account_id:string ->
  script_name:string ->
  ?force:bool ->
  unit ->
  unit Request.t
(** [delete_script ~account_id ~script_name ()] deletes a Worker script. *)

val get_subdomain : account_id:string -> subdomain Request.t
(** [get_subdomain ~account_id] returns the account's [workers.dev] subdomain.
*)
