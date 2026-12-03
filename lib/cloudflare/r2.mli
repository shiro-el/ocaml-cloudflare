(** Cloudflare R2 Control Plane API ([/accounts/{account_id}/r2/buckets]).

    Manages R2 buckets and metadata. For S3-compatible object uploads/downloads
    (Data Plane), use an S3 SigV4 client against the R2 endpoint. *)

type storage_class = Standard | Infrequent_access | Unknown of string

type bucket = {
  name : string;
  creation_date : string option;
  location : string option;
  storage_class : storage_class option;
}

type list_buckets_result = { buckets : bucket list }

val storage_class_to_string : storage_class -> string
val storage_class_of_string : string -> storage_class
val bucket_jsont : bucket Jsont.t

val list_buckets :
  account_id:string ->
  ?name_contains:string ->
  ?start_after:string ->
  ?per_page:int ->
  ?cursor:string ->
  unit ->
  list_buckets_result Request.t
(** [list_buckets ~account_id ()] lists R2 buckets via
    [GET /accounts/{account_id}/r2/buckets]. *)

val get_bucket : account_id:string -> bucket_name:string -> bucket Request.t
(** [get_bucket ~account_id ~bucket_name] fetches metadata for a single R2
    bucket. *)

val create_bucket :
  account_id:string ->
  name:string ->
  ?location_hint:string ->
  ?storage_class:storage_class ->
  unit ->
  bucket Request.t
(** [create_bucket ~account_id ~name ()] creates an R2 bucket. *)

val delete_bucket : account_id:string -> bucket_name:string -> unit Request.t
(** [delete_bucket ~account_id ~bucket_name] deletes an empty R2 bucket. *)
