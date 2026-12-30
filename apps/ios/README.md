# Workfreak for iPhone

Reads steps, workouts, weight, pulse and sleep from Apple Health, and keeps meals and training on the phone. The assistant uses Claude, through the [server](../../server/README.md) with an invite code or directly with your own Anthropic API key. The interface is in Serbian, English, German, Spanish and French. Serbian text in the code is the source, and the translations are in `Common/Lang`.

## Run it

1. Copy `Local.xcconfig.example` to `Local.xcconfig` and set your Apple team ID and server host. Git ignores this file.
2. Open `Workfreak.xcodeproj` in Xcode 26 or later, pick your iPhone and press Run.
3. On the phone, turn on Developer Mode if iOS asks, then allow the Health data.

`SERVER_HOST` is a host name without `https://`. If you leave it empty, the app asks for the address on the Account screen.

If you publish your own build, change the bundle ID `me.workfreak.app` in the project first.

The simulator has no Health data of its own and no camera. `python3 testlab.py open marko` fills it with a made-up user, Health included. [docs/testing.md](../../docs/testing.md) has the rest.

Temporary, while testing: add `DEV_ANTHROPIC_KEY = sk-ant-...` to `Local.xcconfig` and Debug builds connect the assistant with that key on launch, with no invite code. The key is readable inside the Debug app, so use it only on your own devices. Release builds do not carry it. `Shared/DevAccess.swift` lists what to delete when this is no longer needed.

## Layout

- `Workfreak/App`: start, splash screen, pages and the bottom bar
- `Workfreak/Features`: one folder per screen, Today, Meals, Training, Schedule, Assistant and Account
- `Workfreak/Shared`: Health, Keychain, swipes and anything else several screens use
- `Common`: code the iPhone app and the watch app both compile, such as the training plan, exercise figures and colors
- `WorkfreakWatch`: the Apple Watch app
- `WorkfreakWidget`: the Home Screen and Lock Screen widgets
- `WorkfreakUITests` and `TestUsers`: the tests and the made-up users they start from

Swift files placed in these folders show up in Xcode without editing the project.

Colors, components and rules for new screens: [docs/design-system.md](../../docs/design-system.md). `python3 check-design.py` checks the code against them.

## Consent and data

The assistant sends nothing until the person turns on the consent switch on its connection screen. `AssistantClient` checks this before every request. Turning it off also cancels requests in progress. If what the app sends changes, raise `version` in `AssistantConsent.swift` so the app asks again.

The format of each AI company's API lives in its own `AssistantProvider`. `ClaudeProvider` and `OpenAIProvider` are the two so far, and `AssistantCompany` lists them. Our server only works with Claude. The phone holds one own key at a time, stored under its company's name, and consent is separate for each company. The chat, meal photos and suggestions use the shared types in `AssistantProvider.swift` and don't know which company answers.

The Account screen exports everything to `workfreak.json`, without the API key and the server token. "Delete all data" first deletes the account on the server, then everything on the phone, and starts the app over. Anything new that you store has to be added to `Features/Account/UserData.swift`, for both. `UserDefaults` keys are deleted without a list, except `watch.*`, which stops the watch from sending deleted sets back.

Each target has a `PrivacyInfo.xcprivacy`. Keep them in line with the policy on the website.

## Plan and workouts

Calories come from weight, height, sex and age (Mifflin-St Jeor times 1.55), minus what the deadline needs. The formula is in `Plan.compute`. If you change it, raise the version in `Plan.upgrade`, so saved plans are recalculated once.

People can build their own workouts and exercises. `TrainingBook` holds them, and the widget and the watch get a copy. An exercise someone deletes is only hidden, because older sets still need its name.

## Past days

Meals and sets can be added, changed and removed by hand for today and the seven days before it. `Shared/DayStrip.swift` holds the limit. Habit answers can be changed for all four weeks that the open habit card shows. A page returns to today when you leave it, so a new entry doesn't land on the wrong day. Without the assistant, the Meals page offers only manual entry, because photo estimates need Claude.

## Agents

Account, Agents connects the phone to the program in [`mcp`](../../mcp/README.md). [docs/mailbox.md](../../docs/mailbox.md) has the rules. `Mailbox.swift` must stay in step with `mcp/src/crypto.js`. The simulator has no camera, so there the pairing sheet has a text field for the code.

## Widgets

- Intake: calories and protein left for today, on the Home Screen and the Lock Screen
- Habits: this week, plus a button for today's answer
- Training: sets done and the next exercise
- Day: intake, the next free slot, and shortcuts to the camera, training and the assistant

The app writes small summaries to the App Group `group.me.workfreak.app` (`Common/DaySnapshot.swift`, `Common/Glances.swift`) and reloads only the widget whose data changed. The group also holds habit names, this week's answers and last night's bedtime. Calendar data in it is start and end times, never titles. The first build on a device registers that group with your signing team.

A tap on a habit runs `HabitTapIntent` in the app's process, in the background, so the app can also cancel that evening's reminder. Shortcuts open the app through `workfreak://` links, listed in `AppLink`.

## Apple Watch

The watch app shows today's training one set at a time: weight and reps, a rest timer with the next set, exercise swaps, and a summary before the workout is saved. The Digital Crown changes the underlined number, and tapping a number shows minus and plus buttons.

It runs a workout session, so it asks for permission to read heart rate and energy and to save the workout to Apple Health. Without that permission the timer and sets still work. The watch runs one workout session at a time, so starting Apple's Workout app ends this one; what was measured until then is still saved.

The iPhone app embeds the watch app, so installing Workfreak on a phone with a paired watch installs both. To run only the watch app, pick the `WorkfreakWatch` scheme and a watch simulator.

The phone and the watch exchange today's training (type, swapped exercises, weight and reps of each set) over WatchConnectivity. The phone keeps the sets for every training type; the watch only holds what it shows. The watch therefore overrides the phone only when it changed the state the phone sent last. Otherwise the phone merges the two so that no logged set is lost, and sends the result back.

The watch bundle ID is `me.workfreak.app.watchkitapp`. It has to stay the phone's bundle ID plus a suffix.

Development notes, step by step and in Serbian: [docs/sr/ios-dnevnik-razvoja.md](../../docs/sr/ios-dnevnik-razvoja.md).
