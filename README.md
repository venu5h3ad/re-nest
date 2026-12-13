# reNest

A SwiftUI iPhone app that brings back the classic Nest look, and controls a retired
**Nest Secure** alarm through a self-hosted
[nest-secure-resurrection](https://github.com/osahum/nest-secure-resurrection) server.

> **Unofficial and experimental.** reNest isn't affiliated with Google or Nest, and
> nest-secure-resurrection comes with no warranty and no support. Don't rely on this as your
> only alarm, and keep working smoke and CO detectors.

## What's in the app

- **First-run setup**: a welcome screen, a "what you need" guide, then a connect screen that
  accepts the server's pairing link (`nsr://connect?...`) or an address plus access key, and
  tests the connection step by step (server reachable, key accepted, Nest Guard online).
- **Nest Secure**: Off / Home / Away, live state over server-sent events, a passcode keypad
  to turn the alarm off, Nest Detect sensor list, and Guard power/tamper health. The screen
  color follows the state (teal, blue, amber while arming, red for an alarm).
- **Thermostat (demo)**: the classic dial with ticks and a thin target temperature, orange
  when heating, blue when cooling. It simulates a house and isn't connected to hardware.
- **Settings**: see or disconnect the server, re-run setup.

The access key is stored in the iOS Keychain. Your alarm passcode is never saved; it is only
sent to your own server when you turn the alarm off.

## Two settings you must add in Xcode (one time)

The app talks to your server over your home network with plain `http://`, which iOS blocks
by default. Open the **reNest** target, then the **Info** tab, and add:

| Key | Value |
| --- | --- |
| `App Transport Security Settings` > `Allows Local Networking` | `YES` |
| `Privacy - Local Network Usage Description` | `reNest connects to your Nest Secure server on your home network.` |

Without the first, connections fail with an "iOS blocked a plain-http connection" message.
Without the second, iOS won't ask for Local Network permission.

If you reach your server through Tailscale or from outside your home, use an `https://`
address instead (for example `tailscale serve --bg 8420`). iOS blocks plain http to
Tailscale (`100.x`) addresses.

## Setting up the server

See the [nest-secure-resurrection Easy Setup guide](https://github.com/osahum/nest-secure-resurrection/blob/main/docs/EASY_SETUP.md).
In short: run its installer on an always-on Linux machine on your Wi-Fi, pair your Nest Guard
in the browser wizard, then paste the phone pairing link into reNest's setup screen.

## How reNest talks to the server

All calls use `Authorization: Bearer <access key>` against `http://<server>:8420`:

| Purpose | Request |
| --- | --- |
| Reachability | `GET /api/v1/health` |
| State | `GET /api/v1/status` |
| Live updates | `GET /api/v1/events` (server-sent events) |
| Arm Home / Away | `POST /api/v1/command/arm` `{ "mode": "HOME_AND_GUARDING" }` |
| Turn off | `POST /api/v1/command/disarm` `{ "pin": "1234" }` |

## Project layout

```
reNest/
  Models/SecureModels.swift     status + command models (lenient decoding)
  Services/                     SecureAPI (REST + SSE), SecureStore, Keychain, demo thermostat
  Theme/NestTheme.swift         colors and the card style
  Views/Home, Thermostat, Secure, Setup, Settings
```

The Xcode project uses a synchronized folder, so new files under `reNest/` are picked up
automatically.
