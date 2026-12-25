# Architecture

State and IPC live in `services/`, tokens and scaling live in `config/`, reusable widgets live in `components/`, and visual surfaces live in `modules/`.

## Root
- `shell.qml` — Entry point (`//@ pragma UseQApplication` for tray menus). Spawns per-screen `BarWindow`, `ControlCenterWindow`, `NotificationToast`, and `OsdWindow` variants and registers all IPC handlers (`drawer`, `dnd`, `hw`, `osd`, `updates`, `test`, `log`, `theme`).
- `tests.sh` — Stress tests notifications (`./tests.sh notifs`), bar module states and OSD/hardware IPC (`./tests.sh pills`), static checks (`./tests.sh lint`), or both runtime suites (`./tests.sh`).

## `config/`
- `Metrics.qml` — Main user-facing styling and scaling config. Holds `moduleRadius` (`-1` for pills, `>= 0` for boxes), `baseModuleGapX`, `baseModuleGapY`, `baseBarMarginX`, `baseModulePadding`, `cornerRadius`, borders, opacities, and DPI scaling (`scaleFor(screen)`, `scaled(val, scale)`).
- `Theme.qml` — Material 3 color palette singleton that watches `config/colors.json` via `FileView` and animates color changes live (with fallback defaults).
- `Typography.qml` — Uses `Qt.application.font` with `JetBrainsMono NFP` fallback and exposes `size()` and `sizeSmall()`.
- `Commands.qml` — Centralizes external app commands (`terminal`, `mixer`, `netManager`, `iwdManager`, `iwdFallback`) and `Qt.resolvedUrl`-resolved script paths.

## `services/`
- `Logger.qml` — Leveled logger (`error`, `warn`, `info`, `debug`) configured via `QUICKSHELL_LOG_LEVEL` or `quickshell ipc call log level <lvl>`.
- `CompositorAdapter.qml` — Exposes `activeWsId`, `focusMon`, `activeTop`, `activeWinTitle`, `workspaces`, `dispatchWorkspace()`, `stepWorkspace()`, `focusApp()`, and `resolveMode()`, loading the right backend from `services/backends/`.
- `services/backends/` — `HyprlandBackend.qml` (Hyprland Lua/legacy IPC) and `NiriBackend.qml` (`$NIRI_SOCKET` `EventStream` + `niri msg action`).
- `HardwareState.qml` — PipeWire sink/source volume and mute, capslock OSD, and sysfs/`brightnessctl` backlight state. IPC lives in `shell.qml` (`hw`).
- `NetworkState.qml` — Monitors `Quickshell.Networking` (NetworkManager live device/signal/connectivity events) with standalone `iwd` (`iwctl` + sysfs wired) fallback polling when NM is absent.
- `SystemState.qml` — `UPower` battery and `scripts/check_updates.sh` counts (plus compatibility aliases to `NetworkState`). IPC lives in `shell.qml` (`test`).
- `MediaState.qml` — Picks the active MPRIS player (keeping idle sockets alive until closed, filtering out Waterfox, Discord, and social links), tracks playback progress, and runs a single shared `cava` process.
- `NotificationState.qml` — Runs `NotificationServer` (actions, action icons, images, markup/links, inline replies, persistence), manages `histModel` and `toastModel`, and tracks DND/drawer state.

## `components/`
- `IconButton.qml` — Reusable interactive glyph button for media transport controls.
- `BarModule.qml` — Base bar container reading `Metrics.moduleRadius`, `Metrics.baseModulePadding`, and `Metrics.moduleBorderWidth`, with `BarModule.Icon`, `BarModule.Label`, click/wheel signals, and scroll accumulation.
- `SliderRow.qml` — Reusable icon + track + percentage slider row used by `HardwareSliders.qml`.
- `NotificationCard.qml` — Shared toast/history card composing `NotificationHistoryTree.qml`, `NotificationActions.qml`, and `NotificationReplyBar.qml` with per-card hover and horizontal swipe-to-dismiss.
- `MarqueeText.qml` — Scrolls text horizontally when it overflows its container.
- `SpringBehavior.qml` — Shared spring presets (`default`, `instant`, `exit`).

## `modules/`
- `modules/bar/` — `BarWindow.qml` lays out `ClockModule`, `WorkspacesModule`, `IdleModule`, `MprisModule`, `CavaModule`, `WindowTitleModule`, `UpdatesModule`, `SystemTrayModule`, `AudioModule`, `BatteryModule`, `NetworkModule`, `BacklightModule`, and `ControlCenterModule` (`PrivacyModule.qml` is also included as an optional drop-in).
- `modules/controlcenter/` — `ControlCenterWindow.qml` preloads drawer contents asynchronously and hosts `QuickToggles.qml`, `HardwareSliders.qml`, `MprisCard.qml`, and `NotificationHistory.qml`.
- `modules/notifications/` — `NotificationToast.qml` renders floating top-right banners on the focused `isTargetScreen` monitor with per-card hover pause and swipe-to-dismiss.
- `modules/osd/` — `OsdWindow.qml` renders the bottom-center volume, brightness, mic, and capslock popup on the focused `isTargetScreen` monitor.

## `scripts/`
- `check_updates.sh` — Checks Arch, AUR, and Flatpak updates in parallel with a 30-minute `/tmp` cache.
- `update.sh` — Runs `yay` and `flatpak update`, clears the cache, and triggers `quickshell ipc call updates refresh`.

## IPC Reference
- `quickshell ipc call drawer toggle|open|close`
- `quickshell ipc call dnd toggle|on|off`
- `quickshell ipc call hw volUp|volDown|volMute|briUp|briDown|micMute|capsToggle`
- `quickshell ipc call osd show '{"type":"volume","value":0.5,"icon":"󰕾","muted":false}'`
- `quickshell ipc call updates refresh`
- `quickshell ipc call test battery|wifi|ethernet|updates|reset`
- `quickshell ipc call log level error|warn|info|debug`
- `quickshell ipc call theme reload|hardReload`

## Theme JSON (Matugen)
`config/Theme.qml` reads Material 3 hex colors from `config/colors.json` (gitignored) and smoothly animates transitions on `theme reload` or file changes without restarting Quickshell.

`~/.config/matugen/config.toml`:
```toml
[templates.quickshell]
input_path = '~/.config/matugen/templates/quickshell-colors.json'
output_path = '~/.config/quickshell/config/colors.json'
post_hook = 'sh -c "pgrep -x quickshell >/dev/null && quickshell ipc call theme reload >/dev/null 2>&1 || true"'
```

`~/.config/matugen/templates/quickshell-colors.json`:
```json
{
  "background": "{{colors.background.default.hex}}",
  "error": "{{colors.error.default.hex}}",
  "error_container": "{{colors.error_container.default.hex}}",
  "inverse_on_surface": "{{colors.inverse_on_surface.default.hex}}",
  "inverse_primary": "{{colors.inverse_primary.default.hex}}",
  "inverse_surface": "{{colors.inverse_surface.default.hex}}",
  "on_background": "{{colors.on_background.default.hex}}",
  "on_error": "{{colors.on_error.default.hex}}",
  "on_error_container": "{{colors.on_error_container.default.hex}}",
  "on_primary": "{{colors.on_primary.default.hex}}",
  "on_primary_container": "{{colors.on_primary_container.default.hex}}",
  "on_primary_fixed": "{{colors.on_primary_fixed.default.hex}}",
  "on_primary_fixed_variant": "{{colors.on_primary_fixed_variant.default.hex}}",
  "on_secondary": "{{colors.on_secondary.default.hex}}",
  "on_secondary_container": "{{colors.on_secondary_container.default.hex}}",
  "on_secondary_fixed": "{{colors.on_secondary_fixed.default.hex}}",
  "on_secondary_fixed_variant": "{{colors.on_secondary_fixed_variant.default.hex}}",
  "on_surface": "{{colors.on_surface.default.hex}}",
  "on_surface_variant": "{{colors.on_surface_variant.default.hex}}",
  "on_tertiary": "{{colors.on_tertiary.default.hex}}",
  "on_tertiary_container": "{{colors.on_tertiary_container.default.hex}}",
  "on_tertiary_fixed": "{{colors.on_tertiary_fixed.default.hex}}",
  "on_tertiary_fixed_variant": "{{colors.on_tertiary_fixed_variant.default.hex}}",
  "outline": "{{colors.outline.default.hex}}",
  "outline_variant": "{{colors.outline_variant.default.hex}}",
  "primary": "{{colors.primary.default.hex}}",
  "primary_container": "{{colors.primary_container.default.hex}}",
  "primary_fixed": "{{colors.primary_fixed.default.hex}}",
  "primary_fixed_dim": "{{colors.primary_fixed_dim.default.hex}}",
  "scrim": "{{colors.scrim.default.hex}}",
  "secondary": "{{colors.secondary.default.hex}}",
  "secondary_container": "{{colors.secondary_container.default.hex}}",
  "secondary_fixed": "{{colors.secondary_fixed.default.hex}}",
  "secondary_fixed_dim": "{{colors.secondary_fixed_dim.default.hex}}",
  "shadow": "{{colors.shadow.default.hex}}",
  "source_color": "{{colors.source_color.default.hex}}",
  "surface": "{{colors.surface.default.hex}}",
  "surface_bright": "{{colors.surface_bright.default.hex}}",
  "surface_container": "{{colors.surface_container.default.hex}}",
  "surface_container_high": "{{colors.surface_container_high.default.hex}}",
  "surface_container_highest": "{{colors.surface_container_highest.default.hex}}",
  "surface_container_low": "{{colors.surface_container_low.default.hex}}",
  "surface_container_lowest": "{{colors.surface_container_lowest.default.hex}}",
  "surface_dim": "{{colors.surface_dim.default.hex}}",
  "surface_tint": "{{colors.surface_tint.default.hex}}",
  "surface_variant": "{{colors.surface_variant.default.hex}}",
  "tertiary": "{{colors.tertiary.default.hex}}",
  "tertiary_container": "{{colors.tertiary_container.default.hex}}",
  "tertiary_fixed": "{{colors.tertiary_fixed.default.hex}}",
  "tertiary_fixed_dim": "{{colors.tertiary_fixed_dim.default.hex}}"
}
```
