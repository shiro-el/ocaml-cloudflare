(** Cloudflare API v4 standard JSON response envelope. *)

type 'a t = {
  success : bool;
  result : 'a option;
  errors : Error.api_error list;
  messages : Error.api_error list;
  result_info : Pagination.result_info option;
}

val decode : status:int -> 'a Jsont.t -> string -> ('a, Error.t) result
(** [decode ~status codec body] decodes a Cloudflare JSON envelope and extracts
    [result] using [codec]. If [success] is [false] or [status] indicates an API
    error, returns [Error (Error.Api ...)]. Non-JSON error bodies return
    [Error (Error.Http ...)]. *)

val decode_unit : status:int -> string -> (unit, Error.t) result
(** [decode_unit ~status body] decodes a Cloudflare JSON envelope whose [result]
    may be [null], absent, or ignored. *)

val decode_page :
  status:int -> 'a Jsont.t -> string -> ('a Pagination.page, Error.t) result
(** [decode_page ~status item_codec body] decodes a Cloudflare list envelope
    into a {!Pagination.type-page}. *)
