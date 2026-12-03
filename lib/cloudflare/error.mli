(** Structured errors returned by the Cloudflare SDK. *)

type api_error = { code : int; message : string; error_chain : api_error list }
(** An individual error or message object from Cloudflare's API envelope. *)

type t =
  | Api of { status : int; errors : api_error list; messages : api_error list }
      (** The Cloudflare API returned an error envelope ([success = false] or
          non-2xx status with structured errors). *)
  | Http of { status : int; body : string }
      (** A non-2xx HTTP response whose body was not a Cloudflare JSON envelope
          (for example, an upstream HTML 502 page). *)
  | Decode of { message : string; body : string }
      (** Response JSON decoding failed. *)
  | Encode of string  (** Request JSON encoding failed. *)
  | Transport of string  (** Network, TLS, or transport-level error. *)

val api_error_jsont : api_error Jsont.t
(** Codec for {!api_error}. *)

val is_retryable : t -> bool
(** [is_retryable err] is [true] for transient errors (HTTP 429, 500–504, or
    transport failures). *)

val pp_api_error : Format.formatter -> api_error -> unit
(** Pretty-printer for {!api_error}. *)

val pp : Format.formatter -> t -> unit
(** Pretty-printer for {!t}. *)

val to_string : t -> string
(** [to_string err] formats [err] as a human-readable string. *)
