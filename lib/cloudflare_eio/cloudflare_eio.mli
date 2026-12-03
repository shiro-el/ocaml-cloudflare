(** OCaml 5 Eio HTTP/TLS transport adapter for {!Cloudflare}. *)

type t
(** A configured Cloudflare API client backed by [Eio] and [cohttp-eio]. *)

val create_with :
  ?base_url:string ->
  ?retry:Cloudflare.Retry.policy ->
  ?tls_config:Tls.Config.client ->
  net:_ Eio.Net.t ->
  clock:_ Eio.Time.clock ->
  Cloudflare.Auth.t ->
  t
(** [create_with ~net ~clock auth] builds a client from explicit Eio network and
    clock capabilities.

    When [tls_config] is omitted, system root CAs are loaded via [Ca_certs].
    Each request runs inside its own short-lived [Eio.Switch] so sockets are
    closed deterministically. *)

val create :
  ?base_url:string ->
  ?retry:Cloudflare.Retry.policy ->
  ?tls_config:Tls.Config.client ->
  env:< net : _ Eio.Net.t ; clock : _ Eio.Time.clock ; .. > ->
  Cloudflare.Auth.t ->
  t
(** [create ~env auth] is a convenience wrapper around {!create_with} that
    extracts [net] and [clock] from [env]. *)

val call : t -> 'a Cloudflare.Request.t -> ('a, Cloudflare.Error.t) result
(** [call client req] executes [req], retrying transient failures (HTTP 429 with
    [Retry-After], HTTP 500–504, and transport exceptions) according to the
    client's {!Cloudflare.Retry.policy}. *)

val collect_pages :
  t ->
  (page:int -> 'a Cloudflare.Pagination.page Cloudflare.Request.t) ->
  ('a list, Cloudflare.Error.t) result
(** [collect_pages client make_req] fetches pages starting at [page = 1] until
    {!Cloudflare.Pagination.next_page} returns [None], returning all items in
    order. *)

val collect_cursor :
  t ->
  (cursor:string option -> 'a Cloudflare.Pagination.page Cloudflare.Request.t) ->
  ('a list, Cloudflare.Error.t) result
(** [collect_cursor client make_req] fetches cursor-paginated endpoints (such as
    {!Cloudflare.Kv.list_keys}) until {!Cloudflare.Pagination.next_cursor}
    returns [None], returning all items in order. *)
