(** Cloudflare DNS Records API ([/zones/{zone_id}/dns_records]). *)

type record_type =
  | A
  | AAAA
  | CNAME
  | TXT
  | MX
  | NS
  | SRV
  | CAA
  | PTR
  | HTTPS
  | SVCB
  | Other of string

type record = {
  id : string;
  record_type : record_type;
  name : string;
  content : string;
  ttl : int;
  proxied : bool option;
  proxiable : bool option;
  priority : int option;
  comment : string option;
  tags : string list;
  created_on : string option;
  modified_on : string option;
}

type record_input = {
  record_type : record_type;
  name : string;
  content : string;
  ttl : int option;
  proxied : bool option;
  priority : int option;
  comment : string option;
  tags : string list option;
}

val record_type_to_string : record_type -> string
val record_type_of_string : string -> record_type
val record_jsont : record Jsont.t
val record_input_jsont : record_input Jsont.t

val make_input :
  record_type:record_type ->
  name:string ->
  content:string ->
  ?ttl:int ->
  ?proxied:bool ->
  ?priority:int ->
  ?comment:string ->
  ?tags:string list ->
  unit ->
  record_input
(** Convenience constructor for {!record_input}. *)

val list :
  zone_id:string ->
  ?record_type:record_type ->
  ?name:string ->
  ?content:string ->
  ?proxied:bool ->
  ?page:int ->
  ?per_page:int ->
  unit ->
  record Pagination.page Request.t
(** [list ~zone_id ()] builds a [GET /zones/{zone_id}/dns_records] request. *)

val get : zone_id:string -> record_id:string -> record Request.t
(** [get ~zone_id ~record_id] fetches a single DNS record. *)

val create : zone_id:string -> record_input -> record Request.t
(** [create ~zone_id input] creates a DNS record. *)

val update :
  zone_id:string -> record_id:string -> record_input -> record Request.t
(** [update ~zone_id ~record_id input] replaces a DNS record via [PUT]. *)

val patch :
  zone_id:string ->
  record_id:string ->
  ?record_type:record_type ->
  ?name:string ->
  ?content:string ->
  ?ttl:int ->
  ?proxied:bool ->
  ?priority:int ->
  ?comment:string ->
  ?tags:string list ->
  unit ->
  record Request.t
(** [patch ~zone_id ~record_id ()] partially updates a DNS record via [PATCH].
*)

val delete : zone_id:string -> record_id:string -> string Request.t
(** [delete ~zone_id ~record_id] deletes a DNS record and returns its ID. *)
