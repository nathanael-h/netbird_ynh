NetBird connects your devices into a private WireGuard®-based overlay network, with peer-to-peer connections, NAT traversal and fine-grained access policies.

This package installs the self-hosted NetBird control plane and its web dashboard:

- **Management**: stores the network configuration and serves the dashboard API
- **Signal**: helps peers negotiate direct connections
- **Relay** with embedded **STUN**: relays traffic when a direct connection is impossible
- **Dashboard**: web interface to manage peers, groups, access policies, setup keys, DNS and routes

Users log in with their YunoHost account through the Dex app.
