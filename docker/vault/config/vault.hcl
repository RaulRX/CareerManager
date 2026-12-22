ui = true

storage "file" {
  path = "/vault/file"
}

listener "tcp" {
  address     = "0.0.0.0:8200"
  tls_disable = true # LOCAL ONLY: never disable TLS outside a local environment
}

api_addr = "http://127.0.0.1:8200"
