# Amperity Event Streams SDK for iOS

Collects events from an iOS app and sends them to your Amperity event stream.

Version 1.0.0. Requires iOS 26.0 or later. No third-party dependencies.

## Install

Swift Package Manager. Add the package, then `import Amperity`. There is one library product,
`Amperity`.

```swift
dependencies: [
    .package(url: "https://github.com/amperity/event-streams-ios", from: "1.0.0")
]
```

## Use

Start it once, early, and keep what it returns. The instance is the only way to call the SDK.

```swift
import Amperity

func startAmperity() async -> Amperity? {
    await Amperity.start(
        writeKey: "<your write key>",
        endpoint: "https://<your-tenant>.amperity.com",
        consentConfigured: true
    )
}

func report(sdk: Amperity) async {
    _ = await sdk.track("Order Completed", properties: ["total": .double(42.0)])
    _ = await sdk.identify(userId: "user-123")
}
```

`start` returns `nil` if the write key or endpoint is blank. It does not crash your app.

## Consent

Nothing is collected until consent is granted: not sent, and not written to the device. Report the
visitor's decision with `consent(granted:)`. An undecided visitor is treated as a refusal.

## Privacy

The package ships a privacy manifest. It describes what the SDK itself sends. Traits and properties
are whatever your app passes in, so your own App Store privacy label has to describe them.

The SDK uses no advertising identifier, asks for no permission and shows no prompt.

## Licence

Apache-2.0. See [LICENSE](LICENSE) and [NOTICE](NOTICE).
