(lang dune 3.16)

(name ocaml-cloudflare)

(generate_opam_files true)

(source
 (github shiro-el/ocaml-cloudflare))

(license MIT)

(authors "Jae Lee <jae0406whan@gmail.com>")

(maintainers "Jae Lee <jae0406whan@gmail.com>")

(package
 (name cloudflare)
 (synopsis "Sans-IO Cloudflare API v4 SDK for OCaml")
 (description
  "A modular, runtime-agnostic (Sans-IO) Cloudflare API v4 SDK for OCaml 5, powered by jsont codecs. Pair with cloudflare-eio for direct-style HTTP execution.")
 (depends
  (ocaml (>= 5.1))
  (dune (>= 3.16))
  (jsont (>= 0.2.0))
  (bytesrw (>= 0.1.0))
  (uri (>= 4.2.0))
  (alcotest :with-test)
  (odoc :with-doc)))

(package
 (name cloudflare-eio)
 (synopsis "Eio HTTP transport for the OCaml Cloudflare SDK")
 (description
  "Direct-style OCaml 5 Eio HTTP/TLS client adapter for the cloudflare Sans-IO SDK, with automatic retry and pagination helpers.")
 (depends
  (ocaml (>= 5.1))
  (dune (>= 3.16))
  (cloudflare (= :version))
  (eio (>= 1.0))
  (cohttp (>= 6.0.0))
  (cohttp-eio (>= 6.0.0))
  (http (>= 6.0.0))
  (tls (>= 1.0.0))
  (tls-eio (>= 1.0.0))
  (domain-name (>= 0.4.0))
  (ca-certs (>= 1.0.0))
  (mirage-crypto-rng (>= 1.2.0))
  (uri (>= 4.2.0))
  (eio_main :with-test)
  (alcotest :with-test)
  (odoc :with-doc)))
