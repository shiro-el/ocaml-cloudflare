(** Cloudflare User API Tokens ([/user/tokens]). *)

type status = Active | Disabled | Expired | Unknown of string

type verify_result = {
  id : string;
  status : status;
  not_before : string option;
  expires_on : string option;
}

type token = {
  id : string;
  name : string;
  status : status;
  issued_on : string option;
  modified_on : string option;
  not_before : string option;
  expires_on : string option;
  last_used_on : string option;
}

val status_to_string : status -> string
val status_of_string : string -> status
val verify_result_jsont : verify_result Jsont.t
val token_jsont : token Jsont.t

val verify : unit -> verify_result Request.t
(** [verify ()] verifies the currently configured Bearer API token via
    [GET /user/tokens/verify]. *)

val list : ?page:int -> ?per_page:int -> unit -> token Pagination.page Request.t
(** [list ()] lists user API tokens via [GET /user/tokens]. *)

val get : token_id:string -> token Request.t
(** [get ~token_id] fetches metadata for a single user API token. *)

val delete : token_id:string -> string Request.t
(** [delete ~token_id] deletes a user API token and returns its ID. *)
