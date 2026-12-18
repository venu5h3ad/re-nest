# reNest

A SwiftUI iPhone app that brings back the classic Nest look for Nest hardware that outlived
Google's cloud. You add the products you have; each one connects through a server you run. WARNING: Most of this is vibe coded, if you would like to know.

| Product | Connects through | Notes |
| --- | --- | --- |
| Nest Learning Thermostat, Gen 1 and 2 | [NoLongerEvil](https://github.com/codykociemba/NoLongerEvil-Thermostat) self-hosted server | The thermostat needs NoLongerEvil firmware so it checks in to that server. Google ended online support for these models on 25 Oct 2025. |
| Nest thermostats (and any HomeKit thermostat) | [Homebridge](https://homebridge.io) + [Nest Accfactory](https://github.com/n0rt0nthec4t/homebridge-nest-accfactory) | Accfactory signs in to your Google/Nest account. reNest talks to Homebridge's web API. Homebridge must run in insecure mode (`-I`). |
| Nest cameras, direct from your account | Google Home account, using the refresh token from the Nest Accfactory sign-in helper | The phone does what Accfactory does: signs in, finds cameras, and sets up WebRTC live video. No server needed. Unofficial Google endpoints; can break. Needs the WebRTC package (below). |
| Nest Secure (Guard, Detect, Tag) | [nest-secure-resurrection](https://github.com/osahum/nest-secure-resurrection) server | Optional. Only needed if you own a Nest Secure. |
| Demo thermostat | nothing | Simulated, for trying the dial. |

> **Unofficial and experimental.** reNest isn't affiliated with Google or Nest. The projects
> above are community work with no warranty. None of this is a certified alarm system; keep
> working smoke and CO detectors.



## Nest Protect (read-only)

Add product > **Nest Protect** reads your smoke / CO alarms from your Nest account, the way the Home
Assistant Nest Protect integration does. You paste three things from a signed-in browser: the Google
`issue_token` address, the cookie and the API key (see https://github.com/iMicknl/ha-nest-protect for how
to get them). It uses Nest's own web service, which isn't an official API and could stop working. It can
show status, batteries and alarms and checks every 30 seconds while the app is open, but it can't hush or
test an alarm, and it is not a replacement for the Nest / Google Home app's alerts. The cookie works like a
sign-in, so it is stored only in the iPhone Keychain, sent only to Google and Nest, and removable in Settings.

## Doorbells, sensors and locks

- **Doorbells** (Nest Hello, Nest Doorbell) come through the same Google Home sign-in as cameras, so they
  appear as camera cards with a bell badge and open the same live view.
- **Temperature Sensors** are read from your Nest account along with Protects (same three pasted values).
- **Nest x Yale locks** use the same three pasted values. reNest listens to Nest's lock service
  (`grpc-web.production.nest.com`) for the lock state and battery every 30 seconds, and can Lock and Unlock.
  Unlocking always asks you to confirm first. The protocol was read from krozgrov's open-source
  [ha-nest-yale-integration](https://github.com/krozgrov/ha-nest-yale-integration) and is untested here
  against a real lock, unofficial, and could stop working. Don't rely on it to secure your home. Guest PIN
  management isn't included. Without a Nest account, the Demo home still has pretend locks.
- Nest speakers, displays and Wifi points can't be controlled by reNest.

## First launch and saved data

The first time you open reNest you create a home: a name, and a city for the weather. The home starts
empty and you add products from the home screen. Or choose **Try the demo house** to start with the
demo home already on. Everything is kept on the phone and is there next launch: the home name and city,
what you connect (secrets in the Keychain), and any pretend products you add in the demo house.
Settings > Reset demo house forgets the pretend products.

## Demo home

Settings > Demo > **Demo home** fills the app with pretend Nest products: six thermostats (heating, cooling,
heat-cool, off, eco and offline), four cameras that show a simulated picture, and a Nest Secure with door,
window and motion sensors (Home / Away / Off work, any passcode disarms). Nothing is sent anywhere. It is
meant for trying every screen with no hardware and no accounts.

With Demo home on, **Add product** also lists seven pretend products (thermostat, camera, doorbell, Nest
Detect, Protect, Temperature Sensor, lock). Each walks through the old app's setup pages with the original
pictures (intro, get ready, scan or entry key, connecting, name it) and then appears in the demo house.

## Privacy

reNest writes no logs, uses no analytics, and has no background modes: it only talks to your products while
it is open. Credentials are kept in the iOS Keychain.

## What's in the app

- (also all media contents under the ReNest folder
 are open for other projects)

- **Home screen**: overcast sky with clouds, the wordmark between a menu and a gear, a big
  Home/Away circle if you have a Nest Secure, and one round button per thermostat (orange
  while heating, blue while cooling, dark gray otherwise).
- **Thermostat**: flat full-bleed color, the tick-ring dial (drag it, or use the chevrons),
  humidity, mode (Heat / Cool / Heat • Cool / Off) and a bottom bar. ECO, FAN, SCHEDULE and
  HISTORY are drawn but not wired up yet.
- **Add a product**: styled after the old Nest setup screens, with a live connection test and
  a "Connected" / "Something went wrong" result for each product.
- **Nest Secure**: Off / Home / Away, live state, passcode keypad, Detect sensors, Guard health.
- **Settings**: see, add or disconnect each product.

Secrets (the NoLongerEvil API key, the Homebridge password, the Nest Secure access key) are
stored in the iOS Keychain. Your alarm passcode is never saved.

## Two settings you must add in Xcode (one time)

Your servers are on your home network and usually speak plain `http://`, which iOS blocks by
default. Open the **reNest** target, then the **Info** tab, and add:

| Key | Value |
| --- | --- |
| `App Transport Security Settings` > `Allows Local Networking` | `YES` |
| `Privacy - Local Network Usage Description` | `reNest connects to your Nest servers on your home network.` |


For direct Nest camera video, add Google's WebRTC library: **File > Add Package Dependencies**, enter
`https://github.com/stasel/WebRTC`, and add the **WebRTC** product to the reNest target. Without it the app
still builds, and the camera screen says what is missing.

Plain http is only accepted for private addresses (`192.168.x.x`, `10.x`, `172.16-31.x`,
`.local`). Anything else must be `https://`. iOS blocks plain http to Tailscale (`100.x`)
addresses; use `tailscale serve` for https.

## How reNest talks to each source

**NoLongerEvil** control API (default port 8082), with `Authorization: Bearer <API key>` only if
you turned on the server's control login:

| Purpose | Request |
| --- | --- |
| Reachability | `GET /health` |
| List thermostats | `GET /api/devices` |
| Set target / mode | `POST /command` `{ "serial", "command": "set_temperature" \| "set_mode", "value" }` (°C) |

**Homebridge** web API (default port 8581):

| Purpose | Request |
| --- | --- |
| Sign in | `POST /api/auth/login` (or `/api/auth/noauth` when login is off) |
| List thermostats | `GET /api/accessories` (service type `Thermostat`) |
| Set target / mode | `PUT /api/accessories/{uniqueId}` `{ "characteristicType": "TargetTemperature" \| "TargetHeatingCoolingState", "value" }` |

**Nest Secure** (port 8420), all with `Authorization: Bearer <access key>`:
`GET /api/v1/health`, `GET /api/v1/status`, `GET /api/v1/events` (SSE),
`POST /api/v1/command/arm`, `POST /api/v1/command/disarm`.

## Project layout

```
reNest/
  Models/SecureModels.swift         Nest Secure status + command models
  Services/Thermostat/              ThermostatStore, NLEBackend, HomebridgeBackend, shared types
  Services/NestCloud/               Google Home sign-in, Foyer gRPC client, camera list, WebRTC live video
  Services/                         SecureAPI (REST + SSE), SecureStore, Keychain
  Theme/NestTheme.swift             colors, Google Sans type, button style
  Fonts/                            Google Sans (SIL Open Font License; OFL.txt included)
  Views/Home, Thermostat, Cameras, Secure, Setup, Settings
```

The Xcode project uses a synchronized folder, so new files under `reNest/` are picked up
automatically.
