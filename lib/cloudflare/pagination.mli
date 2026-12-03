(** Pagination metadata and page container for Cloudflare list endpoints. *)

type result_info = {
  page : int option;
  per_page : int option;
  count : int option;
  total_count : int option;
  total_pages : int option;
  cursor : string option;
}
(** Pagination metadata returned in Cloudflare's [result_info] field. *)

type 'a page = { result : 'a list; result_info : result_info option }
(** A single page of results from a list endpoint. *)

val result_info_jsont : result_info Jsont.t
(** Codec for {!type-result_info}. *)

val next_page : result_info -> int option
(** [next_page info] returns [Some (page + 1)] when [page] and [total_pages] are
    present and [page < total_pages], or [None] otherwise. *)

val next_cursor : result_info -> string option
(** [next_cursor info] returns [Some c] when a non-empty cursor is present. *)
