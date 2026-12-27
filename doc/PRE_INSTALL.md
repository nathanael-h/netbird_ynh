- NetBird needs a **dedicated domain** (for example `netbird.domain.tld`), installed at its root, with no other app on it.
- The [Dex](https://github.com/YunoHost-Apps/dex_ynh) app must be installed first: NetBird uses it to authenticate YunoHost users.

### Ports

Ports that must be reachable from the internet (forward them on your router if the server is behind NAT):

| Port | Protocol | Used for |
|------|----------|----------|
| 443 | TCP | Everything else, through YunoHost's NGINX: dashboard, REST API, login (embedded IdP), management and signal (gRPC and WebSocket), relay (WebSocket) |
| 3478 | UDP | STUN: lets peers discover their public address to connect directly. Opened in the YunoHost firewall by the app |

Ports used only on the server itself (not opened in the firewall; YunoHost picks another free port if one is taken):

| Default port | Service | Used for |
|--------------|---------|----------|
| 8081 | `netbird-management` | Management API, gRPC and embedded IdP, behind NGINX |
| 10000 | `netbird-signal` | Signal gRPC and WebSocket, behind NGINX |
| 33080 | `netbird-relay` | Relay WebSocket, behind NGINX |
| 9091, 9092, 9093 | management, signal, relay | Prometheus metrics (`/metrics`) |
| 9094 | `netbird-relay` | Relay health check |

Peers connect to each other directly over WireGuard on ports chosen by the clients; nothing to open on the server for that.
