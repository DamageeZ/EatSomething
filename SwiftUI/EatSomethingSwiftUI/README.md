# EatSomething SwiftUI

This folder contains a native SwiftUI version of the PWA UI.

## Use in Xcode

1. Create a new iOS App project in Xcode.
2. Set the interface to SwiftUI and language to Swift.
3. Delete the generated `ContentView.swift` and app entry file.
4. Add all `.swift` files from this folder to the app target.
5. Run on iPhone or simulator.

The implementation keeps the same product behavior as the web version:

- business-day date navigation
- TUM eat-api weekly menu caching
- three supported canteens only
- Arcis vs Leopold comparison
- diet filters
- random recommendation
- background translation cache
