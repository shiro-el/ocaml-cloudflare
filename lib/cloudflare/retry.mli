(** Retry and rate-limit backoff policy (Sans-IO). *)

type policy = {
  max_retries : int;
      (** Maximum number of retry attempts after the initial request. *)
  base_delay_s : float;  (** Base delay in seconds for exponential backoff. *)
  max_delay_s : float;
      (** Upper bound in seconds for any computed retry delay. *)
}

val default : policy
(** Default retry policy: up to 3 retries, 0.5s base delay, 10s max delay. *)

val none : policy
(** Disable retries ([max_retries = 0]). *)

val parse_retry_after : string -> float option
(** [parse_retry_after header_value] parses a numeric [Retry-After] delay in
    seconds. Negative values are clamped to [0.0]. *)

val should_retry_status : policy -> attempt:int -> status:int -> bool
(** [should_retry_status policy ~attempt ~status] is [true] when [attempt]
    (0-based) is below [policy.max_retries] and [status] is transient (429 or
    500–504). *)

val delay_for : policy -> attempt:int -> retry_after:float option -> float
(** [delay_for policy ~attempt ~retry_after] computes the sleep duration in
    seconds before retry [attempt] (0-based), honoring [retry_after] when
    present and clamping to [policy.max_delay_s]. *)
