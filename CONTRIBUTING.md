# Contributing

Thanks for your interest in Scooter Scouter!

## Getting started

1. Install [XcodeGen](https://github.com/yonaskolb/XcodeGen): `brew install xcodegen`
2. Generate the project: `xcodegen generate`
3. Open `ScooterScouter.xcodeproj` and set your signing team (a free Apple ID works).

The Xcode project is generated from `project.yml` — edit that, not the `.xcodeproj`
(which is gitignored and regenerated).

## Guidelines

- **Keep it simple.** The app's whole point is a clean, uncluttered map — new UI
  should earn its place.
- **SwiftUI + MapKit only** — no third-party SDKs or map providers.
- **No trackers, analytics, or off-device data collection.** Ever. Location stays
  on the device.
- Match the surrounding code style, and run the app on a simulator or device before
  opening a PR.

## Data

The app reads public [GBFS](https://gbfs.org) feeds. Please respect the operators'
feed terms and the open-data attribution shown in the app's About screen. Don't add
features that store or resell historical vehicle-position data.

## Reporting issues

Open a GitHub issue with steps to reproduce, your iOS version, and a screenshot if
the problem is visual.
