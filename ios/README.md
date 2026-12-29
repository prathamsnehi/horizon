# Horizon for iPhone

Open `ios/horizon.xcodeproj` in full Xcode. Select the horizon scheme and an iPhone running iOS 18.6 or newer. Physical devices require signing. The first build resolves Swift packages over the network.

MapKit supplies the map and nearby places. Generating Sidequests requires network access to the configured Firebase project. The app stores memories in SwiftData with private CloudKit sync. Check the [release blockers](../docs/todo.md) before shipping, including disabled App Check enforcement.

## Verify

Run from the repository root without booting a simulator.

```sh
xcodebuild -project ios/horizon.xcodeproj -scheme horizon \
  -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
swift scripts/verify_world_atlas.swift
```

Follow the [city checks](docs/city-metro.md#verification) for boundary changes. There is no shared iOS test target. Exercise affected flows on a visible simulator or device. Check both color schemes, VoiceOver, Dynamic Type and Reduce Motion for UI changes.

See the [product vision](docs/vision.md), [screen behavior](docs/design.md), [architecture](docs/architecture.md) and the [callable contract](../functions/docs/api-contracts.md).

## Discovery research

The [catalog and photography trials](docs/research/discovery.md) and [place quality assessment](docs/research/quest-locations.md) describe proposed experiments. The [benchmark](../scripts/place_benchmark/README.md) runs separately from the app.
