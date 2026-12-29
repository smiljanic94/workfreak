# Workfreak

**Say what you ate or lifted. Workfreak logs it and tells you what is left for today.**

A free, open source app for losing weight, on iPhone and Apple Watch.

[Website](https://www.workfreak.me/en) · [Try it](#try-it) · [How it works](#how-it-works) · [Privacy](#privacy) · [Contribute](CONTRIBUTING.md)

![Workfreak on iPhone and Apple Watch: today's calories and habits, a chat that logs a lunch and two sets of squats, and a squat set on the watch](docs/readme/hero.png)

## Why

- **One app instead of five.** Food, training, sleep, habits and free time are in one place, so the assistant can answer from all of them.
- **Your log stays on your phone.** There is no account, and our server has no copy that it can read.
- **AI is up to you.** Log by hand, or use the assistant with your own Anthropic or OpenAI key.

## Screens

![Four screens: meals eaten today, today's workout with an animated squat, sets and rest on Apple Watch, and a weekly review that found two evenings over the goal](docs/readme/screens.png)

<details>
<summary><b>More screens</b></summary>
<br>

![Four screens: strength and weight over eight weeks, four weeks of a stretching habit, today's calendar with free slots, and the details behind today's calories](docs/readme/more-screens.png)

</details>

The numbers and the chat are made up. The app is in English, German, Spanish, French and Serbian.

## Try it

Workfreak is at version 0.1 and not on the App Store yet.

**On an iPhone or in the simulator.** You need a Mac with Xcode 26 or later.

```bash
git clone https://github.com/smiljanic94/workfreak.git
cd workfreak/apps/ios
cp Local.xcconfig.example Local.xcconfig    # set your Apple team ID and clear SERVER_HOST
open Workfreak.xcodeproj                    # then press Run
```

**Without a phone.** Let Claude Code read and log a made-up day. You need Claude Code and Node 20 or later. Start in the `workfreak` folder.

```bash
cd mcp && npm ci
claude mcp add workfreak-demo -- node "$PWD/bin/workfreak-mcp.js" demo
```

Then ask it "What do I have left today?"

## How it works

```mermaid
flowchart TD
    phone["<b>iPhone</b><br/>your log"]
    server["Our server<br/>optional"]
    ai["Claude or<br/>OpenAI"]
    agent["Agent on<br/>your computer"]
    claude["Claude"]

    phone <-->|invite code| server
    phone <-->|your own key| ai
    server <-->|encrypted copy| agent
    server <-->|messages| claude
```

With your own key, the phone talks straight to the AI company. With an invite code, messages pass through the server, which counts them but doesn't store them. An agent such as Claude Code gets an encrypted copy that the server can't open.

[The full picture](docs/architecture.md) · [The encryption](docs/mailbox.md)

## Privacy

| | What |
| --- | --- |
| **Stays on the phone** | Meal and workout database, raw Apple Health data, meeting names |
| **Goes to the assistant, if you agree** | Messages, photos, meals, workouts, habits, notes, goals, the weekly review, busy hours, and health numbers such as weight and sleep |
| **Never sent by the app** | Name, email, date of birth, location |

An agent you connect gets meals, workouts, goals and notes, and health numbers only if you turn them on. The [privacy policy](https://www.workfreak.me/en/privacy) has the details.

## Not tested yet

OpenAI with a real key, pairing an agent with a real phone's camera, and sync between a real iPhone and Apple Watch. If you try one, [tell us how it went](https://github.com/smiljanic94/workfreak/issues).

## The code

| Folder | What it is | Built with |
| --- | --- | --- |
| [`apps/ios`](apps/ios/README.md) | iPhone app, watch app and widgets | SwiftUI |
| [`apps/web`](apps/web/README.md) | Website | Next.js |
| [`server`](server/README.md) | Invite codes, daily limits and the encrypted mailbox | Node, Postgres |
| [`mcp`](mcp/README.md) | Connects an agent to your log | Node |

Each folder runs on its own. Also useful: the [design system](docs/design-system.md) and [how to deploy](docs/deploy.md).

## Contributing

Bug reports, ideas and pull requests are welcome. Start with [CONTRIBUTING.md](CONTRIBUTING.md), and report security problems [privately](SECURITY.md).

[MIT license](LICENSE). The App Store badge belongs to Apple. The app gives estimates, not medical advice.
