# dms-warp

Cloudflare WARP for [DankMaterialShell](https://github.com/AvengeMedia/DankMaterialShell).

<p align="center"><img src="docs/panel.png" width="420" alt="WARP panel with mode and 1.1.1.1 for Families options"></p>

- **Instant state.** Follows `warp-cli -l status`, a stream that prints on every change, so the bar never polls.
- **One click connects or disconnects** your tunnel; right click opens the panel. Click deliberately: the left click changes your connection.
- **Modes:** WARP, WARP+DoH, DoH only, Proxy. Switching keeps you connected.
- **1.1.1.1 for Families:** block malware, or malware and adult content.
- **Tunnel details** while connected (refreshed only while the panel is open).
- Control Center tile.

## Install

```sh
git clone https://github.com/Matnazar-Matnazarov/dms-warp ~/.config/dms/plugins/dmsWarp
dms ipc call plugin-scan scan && dms ipc call plugins enable dmsWarp
```

Then add **WARP** to a bar in **Settings → Widgets**. Needs `warp-cli` (`cloudflare-warp-bin` on Arch).

## Settings

| Setting | Default |
|---|---|
| Show “WARP” label | off |
| Hide while disconnected | off |
| `warp-cli` path | `warp-cli` |

## Troubleshooting

If WARP will not connect after a kernel update and `journalctl -u warp-svc` shows `nft … Could not process rule`, the running kernel no longer matches the installed modules. Reboot.

MIT © Matnazar Matnazarov
