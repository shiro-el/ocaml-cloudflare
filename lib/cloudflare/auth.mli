(** Authentication credentials for the Cloudflare API v4. *)

type t =
  | Api_token of string
      (** Scoped Bearer API Token (recommended by Cloudflare). *)
  | Api_key of { email : string; key : string }
      (** Legacy Global API Key paired with the account email address. *)

val api_token : string -> t
(** [api_token token] creates Bearer token credentials. *)

val api_key : email:string -> key:string -> t
(** [api_key ~email ~key] creates legacy Global API Key credentials. *)

val headers : t -> (string * string) list
(** [headers auth] returns the HTTP authentication headers for [auth]. *)
