# In Reserve 3D

A SwiftUI and Metal exercise viewer for iOS. Drag to orbit, pinch to zoom, or pause halfway through a rep and inspect it from the side. All three demos run offline.

[![A dumbbell bench press in In Reserve 3D](Docs/cover.png)](https://inreserve.willfeldman.com/)

**Looking for the workout tracker?** [In Reserve for iPhone](https://inreserve.willfeldman.com/) brings the viewer together with 588 exercises, set logging and your training history.

## Run it

1. Open `InReserve3D.xcodeproj` in Xcode. Select the shared **InReserve3D** scheme.
2. Choose an iOS 17 or newer simulator with Metal support and press Run. For a physical device, set a unique bundle identifier and your signing team first.
3. Pick the bench press, goblet squat or barbell curl. Use the half-speed button to slow down a lift. Reset restores the original angle and scale.

There are no package dependencies, accounts or API keys. The sample asks for no Health access and makes no network requests. The full app link opens the product website only when tapped.

## Reuse the viewer

Add the Swift files in `Viewer` to your iOS target. Add each file in `Viewer/Resources` to Copy Bundle Resources at the bundle root. Use the view on the main actor.

```swift
import SwiftUI

struct PressPreview: View {
    @State private var camera = MovementCamera()

    var body: some View {
        MovementStage(exercise: .press, active: true, speed: 0.5, camera: camera)
            .frame(height: 420)
    }
}
```

Set speed to zero to pause while keeping camera gestures available. Stop drawing when the scene is inactive. Use a fresh camera when changing exercises. See the example in [Demo](Demo/InReserve3D.swift).

## How it works

- [MovementStage](Viewer/MovementStage.swift) loads a clip away from the main thread and draws it in an MTKView.
- [MovementCamera](Viewer/MovementCamera.swift) keeps the pinch center steady and bounds orbit, pan and zoom.
- [MovementAsset](Viewer/MovementAsset.swift) decompresses a trusted, bundled clip and its matching mesh. Both start with a little-endian JSON byte count, then a JSON header and binary buffers.
- [MovementRendering](Viewer/MovementRendering.swift) drives the [Metal shader](Viewer/Resources/MovementShader.txt), including the skeleton, moving equipment and muscle highlighting.

The loader is for trusted bundled samples only. Do not feed it arbitrary external files. This repository contains the viewer and three examples. The In Reserve workout tracker is developed separately.

## License

The source, shader and three bundled sample motions and meshes are available under the [MIT License](LICENSE). Base topology and morph inputs use [MakeHuman community data](https://github.com/makehumancommunity/makehuman/tree/master/makehuman/data) released under [CC0](https://creativecommons.org/publicdomain/zero/1.0/), credited to Data Collection AB, Joel Palmius and Jonas Hauquier. The In Reserve name, logo and marketing artwork are reserved. Please replace the mark and branding when distributing your own app.
