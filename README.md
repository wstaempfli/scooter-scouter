# 🛴 Scooter Scouter

**Every shared e-scooter and e-bike in Switzerland, on one live map.**

Stop juggling the Lime, Voi, Bolt, Dott, PubliBike and nextbike apps just to find a
ride. Scooter Scouter aggregates every Swiss shared-mobility provider into one clean,
fast map — with live availability, battery levels, and a one-tap deep link straight
into the operator's app to unlock.

<p>
  <img src="AppStore/screenshots/01-map.png" width="240" alt="Live map">
  <img src="AppStore/screenshots/02-filters.png" width="240" alt="Filters">
  <img src="AppStore/screenshots/03-about.png" width="240" alt="About">
</p>

## Features

- **Live map** of available scooters & e-bikes across Switzerland, colored by provider.
- **Battery-aware markers** — each pin shows the vehicle-type icon ringed by its live battery level.
- **Best ride near me** — one tap finds the closest well-charged vehicle and flies you to it.
- **Explore** — a live "pulse" dashboard: total rides out right now, the scooter/bike mix,
  a provider leaderboard, per-provider city footprints, and superlatives — scopeable by city.
- **Filters** — by vehicle type, provider, and battery level.
- **Deep links** — tap a vehicle → open it directly in the operator's app.
- **Private by design** — no account, no tracking, no analytics. Your location never leaves your device.

## Tech

- **SwiftUI** + **MapKit** (Apple Maps — no API keys, no third-party map SDK).
- iOS 16+, iPhone.
- Data via [GBFS](https://gbfs.org) feeds: the Swiss Open Data Platform Mobility
  (`sharedmobility.ch`), MobiData-BW (live battery/range), and operators' public feeds.
- Project generated with [XcodeGen](https://github.com/yonaskolb/XcodeGen) from
  `project.yml` (no `.xcodeproj` committed).

## Build & run

```bash
brew install xcodegen        # if you don't have it
xcodegen generate            # writes ScooterScouter.xcodeproj
open ScooterScouter.xcodeproj
```

Then in Xcode: pick your team under **Signing & Capabilities** (a free Apple ID works —
signing lasts 7 days), choose your iPhone or a simulator, and press ⌘R. No tokens or
secrets are required.

## Project layout

```
project.yml     XcodeGen project definition
Config/         Info.plist
Sources/
  App/          App entry + root view
  Map/          MapKit map + overlay chrome
  Features/     Markers, vehicle sheet, filters, Explore, About
  Services/     Location + GBFS networking
  Models/       Vehicle / Station / Provider domain models
```

## Data & attribution

Vehicle and station data: “Shared mobility — locations and availability” (GBFS), Swiss
Federal Office of Energy (SFOE), via the Open Data Platform Mobility Switzerland
(opentransportdata.swiss), used under *“Open use — must provide the source.”* Live
battery/range via MobiData-BW and operators' public GBFS feeds. Operator names and brand
colors are trademarks of their respective owners; Scooter Scouter is an independent app,
not affiliated with, endorsed by, or operated by any of them.

## Privacy

No accounts, no tracking, no third-party analytics. Location is used only on-device to
show nearby vehicles and is never transmitted off the device. See the full
[privacy policy](https://wstaempfli.github.io/scooter-scouter-site/privacy.html).

## License

[MIT](LICENSE) © 2026 Wanja Staempfli
