type policy = { max_retries : int; base_delay_s : float; max_delay_s : float }

let default = { max_retries = 3; base_delay_s = 0.5; max_delay_s = 10.0 }
let none = { max_retries = 0; base_delay_s = 0.0; max_delay_s = 0.0 }

let parse_retry_after s =
  match Float.of_string_opt (String.trim s) with
  | Some v when Float.is_finite v -> Some (Float.max 0.0 v)
  | _ -> None

let is_transient_status status = status = 429 || (status >= 500 && status <= 504)

let should_retry_status policy ~attempt ~status =
  attempt < policy.max_retries && is_transient_status status

let delay_for policy ~attempt ~retry_after =
  let raw =
    match retry_after with
    | Some d -> d
    | None ->
        let factor = Float.pow 2.0 (Float.of_int (Int.max 0 attempt)) in
        policy.base_delay_s *. factor
  in
  Float.min policy.max_delay_s (Float.max 0.0 raw)
