# Workfreak for iPhone

Reads steps, workouts, weight, pulse and sleep from Apple Health, and keeps meals and training on the phone. The assistant uses Claude, through the [server](../../server/README.md) with an invite code or directly with your own Anthropic API key. The interface is in Serbian.

## Run it

1. Copy `Local.xcconfig.example` to `Local.xcconfig` and set your Apple team ID and server host. Git ignores this file.
2. Open `Workfreak.xcodeproj` in Xcode 16 or later, pick your iPhone and press Run.
3. On the phone, turn on Developer Mode if iOS asks, then allow the Health data.

`SERVER_HOST` is a host name without `https://`. If you leave it empty, the app asks for the address on the Account screen.

If you publish your own build, change the bundle ID `me.workfreak.app` in the project first.

The simulator has no Health data and no camera, so check those on a phone.

## Layout

- `Workfreak/App`: start, splash screen, pages and the bottom bar
- `Workfreak/Features`: one folder per screen, Today, Meals, Training, Schedule, Assistant and Account
- `Workfreak/Shared`: colors, Health, Keychain, swipes and anything else several screens use

Swift files placed in these folders show up in Xcode without editing the project.

Development notes, step by step and in Serbian: [docs/sr/ios-dnevnik-razvoja.md](../../docs/sr/ios-dnevnik-razvoja.md).
