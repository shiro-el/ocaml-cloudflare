type storage_class = Standard | Infrequent_access | Unknown of string

type bucket = {
  name : string;
  creation_date : string option;
  location : string option;
  storage_class : storage_class option;
}

type list_buckets_result = { buckets : bucket list }

let storage_class_to_string = function
  | Standard -> "Standard"
  | Infrequent_access -> "InfrequentAccess"
  | Unknown s -> s

let storage_class_of_string = function
  | "Standard" -> Standard
  | "InfrequentAccess" -> Infrequent_access
  | s -> Unknown s

let storage_class_jsont =
  Jsont.map ~kind:"R2StorageClass" ~dec:storage_class_of_string
    ~enc:storage_class_to_string Jsont.string

let bucket_jsont =
  let make name creation_date location storage_class : bucket =
    { name; creation_date; location; storage_class }
  in
  Jsont.Object.map ~kind:"R2Bucket" make
  |> Jsont.Object.mem "name" Jsont.string ~enc:(fun (b : bucket) -> b.name)
  |> Codec_util.opt_nullable "creation_date" Jsont.string
       ~enc:(fun (b : bucket) -> b.creation_date)
  |> Codec_util.opt_nullable "location" Jsont.string ~enc:(fun (b : bucket) ->
      b.location)
  |> Codec_util.opt_nullable "storage_class" storage_class_jsont
       ~enc:(fun (b : bucket) -> b.storage_class)
  |> Jsont.Object.finish

let list_buckets_result_jsont =
  let make buckets : list_buckets_result = { buckets } in
  Jsont.Object.map ~kind:"R2ListBucketsResult" make
  |> Jsont.Object.mem "buckets" (Jsont.list bucket_jsont) ~dec_absent:[]
       ~enc:(fun (r : list_buckets_result) -> r.buckets)
  |> Jsont.Object.finish

type create_body = {
  c_name : string;
  c_location_hint : string option;
  c_storage_class : storage_class option;
}

let create_body_jsont =
  let make c_name c_location_hint c_storage_class =
    { c_name; c_location_hint; c_storage_class }
  in
  Jsont.Object.map ~kind:"CreateR2Bucket" make
  |> Jsont.Object.mem "name" Jsont.string ~enc:(fun b -> b.c_name)
  |> Codec_util.opt_nullable "locationHint" Jsont.string ~enc:(fun b ->
      b.c_location_hint)
  |> Codec_util.opt_nullable "storageClass" storage_class_jsont ~enc:(fun b ->
      b.c_storage_class)
  |> Jsont.Object.finish

let base_path account_id =
  Printf.sprintf "/accounts/%s/r2/buckets"
    (Codec_util.encode_segment account_id)

let bucket_path account_id bucket_name =
  Printf.sprintf "%s/%s" (base_path account_id)
    (Codec_util.encode_segment bucket_name)

let list_buckets ~account_id ?name_contains ?start_after ?per_page ?cursor () =
  let query =
    []
    |> Codec_util.add_opt "cursor" cursor
    |> Codec_util.add_opt_int "per_page" per_page
    |> Codec_util.add_opt "start_after" start_after
    |> Codec_util.add_opt "name_contains" name_contains
  in
  Request.make_json ~meth:`GET ~path:(base_path account_id) ~query
    list_buckets_result_jsont

let get_bucket ~account_id ~bucket_name =
  Request.make_json ~meth:`GET
    ~path:(bucket_path account_id bucket_name)
    bucket_jsont

let create_bucket ~account_id ~name ?location_hint ?storage_class () =
  let body =
    Request.json_body create_body_jsont
      {
        c_name = name;
        c_location_hint = location_hint;
        c_storage_class = storage_class;
      }
  in
  Request.make_json ~meth:`POST ~path:(base_path account_id) ~body bucket_jsont

let delete_bucket ~account_id ~bucket_name =
  Request.make_unit ~meth:`DELETE ~path:(bucket_path account_id bucket_name) ()
