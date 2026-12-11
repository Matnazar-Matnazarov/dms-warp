# dms-warp

Cloudflare WARP for [DankMaterialShell](https://github.com/AvengeMedia/DankMaterialShell).

- **Instant state.** Follows `warp-cli -l status`, a stream that prints on every change, so the bar never polls.
- **One click** connects or disconnects; right click opens the panel.
- **Modes:** WARP, WARP+DoH, DoH only, Proxy. Switching keeps you connected.
- **1.1.1.1 for Families:** block malware, or malware and adult content.
- **Tunnel details** while connected (refreshed only while the panel is open).
- Control Center tile.

## Install

```sh
git clone https://github.com/Matnazar-Matnazarov/dms-warp ~/.config/dms/plugins/dmsWarp
dms ipc call plugin-scan scan && dms ipc call plugins enable dmsWarp
```

Then add **WARP** to a bar in Settings → Widgets. Needs `warp-cli` (`cloudflare-warp-bin` on Arch).

## Settings

| Setting | Default |
|---|---|
| Show “WARP” label | off |
| Hide while disconnected | off |
| `warp-cli` path | `warp-cli` |

MIT © Matnazar Matnazarov
