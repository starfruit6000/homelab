# Read-only Kubernetes MCP

Use Streamable HTTP at `https://k8s-mcp${ROUTE_SUFFIX}.${HOMELAB_INTERNAL_SUBDOMAIN}/mcp`.
The cluster's `flux-runtime-info` ConfigMap supplies both values. For example,
`meddle` uses `https://k8s-mcp.home.parents-basement.win/mcp`.

External Secrets generates a separate API key in each cluster. With the intended
kubectl context selected, load the key into the MCP client's environment.

```sh
KUBERNETES_MCP_TOKEN="$(kubectl -n kubernetes-mcp-server get secret mcp-api-key \
  -o jsonpath='{.data.mcp-client}' | base64 --decode)"
export KUBERNETES_MCP_TOKEN
```

Configure the client to use `KUBERNETES_MCP_TOKEN` as its bearer token.
Keep the key out of client configuration files and logs. Envoy checks the
`Authorization` header and removes it before forwarding the request. All clients
share the same read-only Kubernetes ServiceAccount.

After reconciliation, an unauthenticated request to `/mcp` should return HTTP 401.
An authenticated client should be able to list pods. Its tool list should omit
`nodes_log`, `nodes_stats_summary` and write tools.
