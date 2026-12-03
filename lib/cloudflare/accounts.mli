(** Cloudflare Accounts API ([/accounts]). *)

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

val settings_jsont : settings Jsont.t
val account_jsont : account Jsont.t

val list :
  ?name:string ->
  ?page:int ->
  ?per_page:int ->
  unit ->
  account Pagination.page Request.t
(** [list ()] builds a [GET /accounts] request. *)

val get : account_id:string -> account Request.t
(** [get ~account_id] builds a [GET /accounts/{account_id}] request. *)
