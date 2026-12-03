# ocaml-cloudflare

A modular, Sans-IO **Cloudflare API v4** SDK for OCaml 5, powered by [`jsont`](https://erratique.ch/software/jsont) codecs and [`Eio`](https://github.com/ocaml-multicore/eio).

## Design

`ocaml-cloudflare` is split into two packages so your domain code never locks into a single I/O runtime:

- **`cloudflare`** (Sans-IO core): authentication (`Bearer` API Token, Global API Key), Cloudflare v4 response envelope decoding (`success`, `errors`, `messages`, `result`, `result_info`), typed errors (including recursive `error_chain`), pagination metadata, retry policy, and typed service modules. Zero I/O dependencies.
- **`cloudflare-eio`** (OCaml 5 transport): direct-style HTTP/TLS client built on `Eio`, `cohttp-eio`, `tls-eio`, and `ca-certs`, with automatic `429 Retry-After` / `5xx` retries and cursor/page pagination helpers.

## Supported Services

| Service | Module | Source | Operations |
|---|---|---|---|
| Accounts | `Cloudflare.Accounts` | Handwritten | `list`, `get` |
| API Tokens | `Cloudflare.Tokens` | Handwritten | `verify`, `list`, `get`, `delete` |
| Zones | `Cloudflare.Zones` | Handwritten | `list`, `get`, `create`, `delete`, `purge_cache` |
| DNS Records | `Cloudflare.Dns` | Handwritten | `list`, `get`, `create`, `update`, `patch`, `delete` |
| Workers KV | `Cloudflare.Kv` | Handwritten | `list_namespaces`, `create_namespace`, `delete_namespace`, `list_keys`, `get_value`, `put_value`, `delete_value` |
| D1 | `Cloudflare.D1` | Handwritten | `list_databases`, `get_database`, `create_database`, `delete_database`, `query` |
| R2 (Control Plane) | `Cloudflare.R2` | Handwritten | `list_buckets`, `get_bucket`, `create_bucket`, `delete_bucket` |
| Workers | `Cloudflare.Workers` | Handwritten | `list_scripts`, `get_script`, `upload_script`, `delete_script`, `get_subdomain` |
| Pages | `Cloudflare.Pages` | Generated (`cf_codegen`) | 23 operations across projects, deployments, logs, tails, domains |

## Quick Start

```ocaml
let () =
  Eio_main.run @@ fun env ->
  let auth = Cloudflare.Auth.api_token (Sys.getenv "CLOUDFLARE_API_TOKEN") in
  let client = Cloudflare_eio.create ~env auth in
  match Cloudflare_eio.call client (Cloudflare.Zones.list ()) with
  | Ok page ->
      List.iter
        (fun (z : Cloudflare.Zones.zone) ->
          Printf.printf "%s (%s)\n" z.name z.id)
        page.result
  | Error err ->
      Printf.eprintf "Error: %s\n" (Cloudflare.Error.to_string err)
```

### Live Smoke Example

```bash
CLOUDFLARE_API_TOKEN=your_token dune exec examples/smoke.exe
```

## OpenAPI 3 Code Generator (`tools/cf_codegen`)

`tools/cf_codegen` parses Cloudflare's official 29 MB [`cloudflare/api-schemas`](https://github.com/cloudflare/api-schemas) `openapi.json` directly in native OCaml (`jsont.bytesrw`) and emits `.ml`/`.mli` modules with `jsont` codecs and Sans-IO `Cloudflare.Request.t` functions (handling `$ref`, `allOf` composition, single-`$ref` unwrapping, `nullable` fields, envelope unwrapping, and OCaml keyword sanitization):

```bash
curl -fsSL -o /tmp/cf-openapi.json \
  https://raw.githubusercontent.com/cloudflare/api-schemas/main/openapi.json

dune exec tools/cf_codegen/cf_codegen.exe -- \
  --spec /tmp/cf-openapi.json \
  --prefix '/accounts/{account_id}/pages/projects' \
  --module pages \
  --out-dir lib/cloudflare
```

## Development

```bash
opam install . --deps-only --with-test --with-doc
dune build
dune runtest
dune build @doc
opam lint cloudflare.opam cloudflare-eio.opam
```

## Roadmap

- [x] Sans-IO core (`Auth`, `Error`, `Pagination`, `Envelope`, `Retry`, `Request`)
- [x] `cloudflare-eio` transport with TLS, retry, and automatic pagination
- [x] Core services: `Accounts`, `Tokens`, `Zones`, `Dns`, `Kv`, `D1`, `R2`, `Workers`
- [x] Native OCaml OpenAPI 3 → `jsont` code generator (`tools/cf_codegen`) + generated `Pages` module
- [ ] Typed request body records in `cf_codegen` (currently `Jsont.json`)
- [ ] R2 Data Plane (S3 SigV4) companion package
- [ ] Optional `cloudflare-lwt` transport adapter
- [ ] Initial `opam-repository` submission

## License

MIT
