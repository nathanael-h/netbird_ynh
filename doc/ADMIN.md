### First login

The **first YunoHost user who logs in** to the dashboard at `https://__DOMAIN__` becomes the owner of the NetBird account. Make sure you log in first. Users who log in after that join the same account as regular users; the owner can change their role in the dashboard.

### Connecting a device

Install the [NetBird client](https://docs.netbird.io/get-started/install), then run:

```bash
netbird up --management-url https://__DOMAIN__
```

A browser window opens for the YunoHost login. For servers with no browser, create a setup key in the dashboard and run:

```bash
netbird up --management-url https://__DOMAIN__ --setup-key <KEY>
```

### Services

The app runs three services: `__APP__-management`, `__APP__-signal` and `__APP__-relay`. Logs are in `/var/log/__APP__/`. Data (SQLite databases) is in `__DATA_DIR__`.

### Authentication

NetBird runs its own embedded identity provider, configured with Dex as its only login method (local NetBird accounts are disabled). This is set in `__INSTALL_DIR__/management.json` and applied again at each restart.
