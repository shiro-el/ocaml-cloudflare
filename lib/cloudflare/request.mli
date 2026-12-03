(** Sans-IO HTTP request and response representation.

    Every service function in [Cloudflare.*] builds a value of type ['a t]
    without performing any I/O. Pass the request to a transport adapter such as
    [Cloudflare_eio.call] to execute it. *)

type meth = [ `GET | `POST | `PUT | `PATCH | `DELETE ]

type body =
  | Empty
  | Json of string
  | Raw of { content_type : string; content : string }
  | Encode_error of string

type raw_response = {
  status : int;
  headers : (string * string) list;
  body : string;
}

type 'a t = {
  meth : meth;
  path : string;
  query : (string * string) list;
  headers : (string * string) list;
  body : body;
  decode : raw_response -> ('a, Error.t) result;
}

val default_base_url : string
(** ["https://api.cloudflare.com/client/v4"] *)

val to_uri : ?base_url:string -> 'a t -> Uri.t
(** [to_uri ?base_url req] resolves [req.path] and [req.query] against
    [base_url] (defaults to {!default_base_url}). *)

val headers_for : auth:Auth.t -> 'a t -> (string * string) list
(** [headers_for ~auth req] builds the complete HTTP header list including
    authentication, [Accept], and [Content-Type] when a body is present. *)

val json_body : 'a Jsont.t -> 'a -> body
(** [json_body codec value] encodes [value] as compact JSON. If encoding fails,
    returns [Encode_error msg] so callers stay exception-free. *)

val make_json :
  meth:meth ->
  path:string ->
  ?query:(string * string) list ->
  ?headers:(string * string) list ->
  ?body:body ->
  'a Jsont.t ->
  'a t
(** [make_json ~meth ~path codec] builds a request expecting a Cloudflare JSON
    envelope whose [result] decodes with [codec]. *)

val make_unit :
  meth:meth ->
  path:string ->
  ?query:(string * string) list ->
  ?headers:(string * string) list ->
  ?body:body ->
  unit ->
  unit t
(** [make_unit ~meth ~path ()] builds a request expecting a Cloudflare JSON
    envelope where [result] is ignored or null. *)

val make_page :
  meth:meth ->
  path:string ->
  ?query:(string * string) list ->
  ?headers:(string * string) list ->
  'a Jsont.t ->
  'a Pagination.page t
(** [make_page ~meth ~path item_codec] builds a paginated list request. *)

val make_raw :
  meth:meth ->
  path:string ->
  ?query:(string * string) list ->
  ?headers:(string * string) list ->
  ?body:body ->
  (raw_response -> ('a, Error.t) result) ->
  'a t
(** [make_raw ~meth ~path decode] builds a request with a custom response
    decoder (used e.g. for Workers KV raw values). *)

val find_header : string -> (string * string) list -> string option
(** [find_header name headers] looks up [name] case-insensitively. *)
