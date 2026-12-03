type t = Api_token of string | Api_key of { email : string; key : string }

let api_token token = Api_token token
let api_key ~email ~key = Api_key { email; key }

let headers = function
  | Api_token token -> [ ("Authorization", "Bearer " ^ token) ]
  | Api_key { email; key } -> [ ("X-Auth-Email", email); ("X-Auth-Key", key) ]
