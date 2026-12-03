# ocaml-cloudflare

A modular, Sans-IO **Cloudflare API v4** SDK for OCaml 5, powered by [`jsont`](https://erratique.ch/software/jsont) codecs and [`Eio`](https://github.com/ocaml-multicore/eio).

## Design

`ocaml-cloudflare` is split into two packages so your domain code never locks into a single I/O runtime:

- **`cloudflare`** (Sans-IO core): authentication (`Bearer` API Token, Global API Key), Cloudflare v4 response envelope decoding (`success`, `errors`, `messages`, `result`, `result_info`), typed errors, pagination metadata, retry policy, and typed service endpoints (`Zones`, `Dns`, `Kv`, `D1`). Zero I/O dependencies.
- **`cloudflare-eio`** (OCaml 5 transport): direct-style HTTP/TLS client built on `Eio`, `cohttp-eio`, `tls-eio`, and `ca-certs`, with automatic `429 Retry-After` / `5xx` retries and cursor/page pagination helpers.

## Supported Services (MVP)

| Service | Module | Operations |
|---|---|---|
| Zones | `Cloudflare.Zones` | `list`, `get`, `create`, `delete`, `purge_cache` |
| DNS Records | `Cloudflare.Dns` | `list`, `get`, `create`, `update`, `patch`, `delete` |
| Workers KV | `Cloudflare.Kv` | `list_namespaces`, `create_namespace`, `delete_namespace`, `list_keys`, `get_value`, `put_value`, `delete_value` |
| D1 | `Cloudflare.D1` | `list_databases`, `get_database`, `create_database`, `delete_database`, `query` |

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

## Development

```bash
opam install . --deps-only --with-test --with-doc
dune build
dune runtest
dune build @doc
```

## Roadmap

- [x] Sans-IO core (`Auth`, `Envelope`, `Error`, `Pagination`, `Retry`, `Request`)
- [x] `cloudflare-eio` transport with TLS, retry, and automatic pagination
- [x] Handwritten ergonomic MVP: `Zones`, `Dns`, `Kv`, `D1`
- [ ] `cloudflare/api-schemas` OpenAPI 3 code generator for broader service coverage
- [ ] R2 Data Plane (S3 SigV4) companion package
- [ ] Optional `cloudflare-lwt` transport adapter

## License

MIT
