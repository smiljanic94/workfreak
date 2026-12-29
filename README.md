# Workfreak

An iPhone and Apple Watch app for losing weight without keeping five apps open. You say what you ate or lifted, it logs it, and it tells you what is left for today.

[Website](https://www.workfreak.me/en) · [Try it](#try-it) · [How it works](#how-it-fits-together) · [Privacy](#privacy) · [Contribute](#contributing)

![The Today screen, a chat with the assistant and a squat set on Apple Watch](docs/readme/hero.png)

## The idea

Losing weight depends on a few things that usually live in separate apps: food, training, sleep, steps, and whether there is a free hour today. Workfreak puts them on one screen and gives them to an assistant that can answer from your own numbers.

- **Your log stays on your phone.** There is no account. The server keeps no copy that it can read.
- **AI is optional.** You can log everything by hand. If you want the assistant, you bring your own Anthropic or OpenAI key, or an invite code.
- **You can check all of it.** The app, the server and the website are in this repo, under the MIT license.

This is the second Workfreak. The first was a closed web app with accounts and a monthly price. It was [#12 of the day on Product Hunt](https://www.producthunt.com/products/workfreak) in February 2026, but the web was the wrong place for it. I kept the lessons and started again on the phone.

## A look inside

<table>
  <tr>
    <td width="33%"><img src="docs/readme/today.png" alt="Today: 1,050 of 2,200 kcal eaten, weight, heart rate, sleep, walking, three habits and a meal suggestion"></td>
    <td width="33%"><img src="docs/readme/assistant.png" alt="Assistant: a chat that logs a chicken lunch and two sets of squats"></td>
    <td width="33%"><img src="docs/readme/meals.png" alt="Meals: calories, protein, carbs and fat, meals eaten today and meals to repeat"></td>
  </tr>
  <tr>
    <td valign="top"><b>Today.</b> What you ate, burned and slept, your habits, and one suggestion for what to do next.</td>
    <td valign="top"><b>Assistant.</b> Talk, type or send a photo. It logs meals, sets and weight, and you can undo each entry.</td>
    <td valign="top"><b>Meals.</b> Photograph the plate and correct the estimate, or repeat a meal with one tap.</td>
  </tr>
  <tr>
    <td><img src="docs/readme/workout.png" alt="Workout: a lower body session with an animated barbell squat, weight and reps"></td>
    <td><img src="docs/readme/progress.png" alt="Progress: strength up 23 percent and weight down 2.6 kg over eight weeks"></td>
    <td><img src="docs/readme/watch.png" alt="Apple Watch: a squat set with weight, reps and heart rate, and the rest timer"></td>
  </tr>
  <tr>
    <td valign="top"><b>Workout.</b> Every exercise has an animation, last time's numbers and a swap for when the equipment is taken.</td>
    <td valign="top"><b>Progress.</b> Strength next to body weight over eight weeks, to show whether you lose weight and keep your strength.</td>
    <td valign="top"><b>Apple Watch.</b> Log sets from your wrist, with a rest timer and heart rate.</td>
  </tr>
  <tr>
    <td><img src="docs/readme/week.png" alt="Weekly review: down 0.5 kg, Friday and Saturday over the goal, and a deal for this week"></td>
    <td><img src="docs/readme/habits.png" alt="Habits: four weeks of stretching and today's question"></td>
    <td><img src="docs/readme/schedule.png" alt="Schedule: today's calendar and three free slots"></td>
  </tr>
  <tr>
    <td valign="top"><b>Weekly review.</b> What held you back the most, and one change to agree on for the week ahead.</td>
    <td valign="top"><b>Habits.</b> Up to three, to cut down or keep up. Sleep, walks and workouts fill in from Apple Health.</td>
    <td valign="top"><b>Schedule.</b> Free slots between meetings. The assistant sees the hours, never the meeting names.</td>
  </tr>
</table>

These are screens of the real app in the simulator, with made-up numbers and an example chat. There are also Home Screen and Lock Screen widgets, and the app speaks Serbian, English, German, Spanish and French.

## Try it

Workfreak is at version 0.1 and not on the App Store yet. Pick what you want to see:

**The iPhone app.** You need a Mac with Xcode 26 or later. The app runs on iOS 17 and watchOS 10 or later.

```bash
git clone https://github.com/smiljanic94/workfreak.git
cd workfreak/apps/ios
cp Local.xcconfig.example Local.xcconfig    # set your Apple team ID and clear SERVER_HOST
open Workfreak.xcodeproj
```

Press Run. Logging by hand works right away. For the assistant, open Account and add your own API key, or move it from your computer with [workfreak.me/key](https://www.workfreak.me/en/key). The simulator has no camera or Health data, so use a phone for those.

**An agent with your day.** This demo needs only Node 20 or later and Claude Code, no phone. Start in the `workfreak` folder:

```bash
cd mcp
npm ci
claude mcp add workfreak-demo -- node "$PWD/bin/workfreak-mcp.js" demo
```

Then ask Claude Code "What do I have left today?" or tell it "Log a chicken sandwich".

**The server.** Only needed if you want to give other people access through your API key. See [server/README.md](server/README.md).

## How it fits together

The iPhone holds the original data. The server passes messages along and counts them, but it never stores what they say. For agents it stores an encrypted copy that it can't read.

```mermaid
flowchart LR
    health["Apple Health<br/>and Calendar"]
    phone["<b>iPhone app</b><br/>original data"]
    site["workfreak.me"]

    subgraph server["Workfreak server"]
        proxy["Assistant<br/>checks access, counts messages"]
        mailbox["Mailbox<br/>encrypted, no key here"]
        signup["Email signups"]
    end

    subgraph computer["Your computer"]
        mcp["Workfreak MCP<br/>has the key"]
        agent["Claude Code or<br/>Claude Desktop"]
    end

    claude["Claude API<br/>Anthropic"]
    openai["OpenAI API"]

    health -->|read only| phone
    phone <-->|messages| proxy
    proxy <--> claude
    phone <-->|or your own Anthropic key| claude
    phone <-->|or your own OpenAI key| openai
    site --> signup
    phone <-->|encrypted| mailbox
    mailbox <-->|encrypted| mcp
    mcp <--> agent
    agent <--> claude
```

**The assistant in the app.** You ask on the iPhone, and the app sends your message with the numbers it needs. The server adds the API key, passes the message to Claude and forgets it. The message is readable while it passes through. With your own API key, the app skips our server and talks to the company the key is from, Anthropic or OpenAI.

**Your own agents.** You scan a QR code once, which gives the phone and your computer a shared key. The phone leaves an encrypted copy of your day in the mailbox, and the MCP program on your computer decrypts it for your agent. A meal the agent logs goes back the same way and reaches the app the next time you open it. The server never gets the key.

In both cases, the company whose model answers receives what the model reads.

The encryption and the routes are described in [docs/mailbox.md](docs/mailbox.md).

## Privacy

| Where | What |
| --- | --- |
| Stays on your phone | The meal and workout database, raw Apple Health data, meeting names |
| Goes to the assistant, after you agree | Your messages and plate photos, meals, workouts, habits, notes about you, goals, the weekly review, busy and free hours, and weight, calories burned, sleep, steps and resting heart rate as numbers |
| Never sent by the app | Your name, email, date of birth and location. If you type them in a message, they go with it |

You don't have to trust this table. `AssistantContext` in [AssistantStore.swift](apps/ios/Workfreak/Features/Assistant/AssistantStore.swift) builds the text the assistant gets about you. The full version is the [privacy policy](https://www.workfreak.me/en/privacy).

## What works and what doesn't yet

- Meals, workouts, habits, weight, the weekly review and widgets work without AI.
- The assistant uses Claude. OpenAI support is in the app, but nobody has tested it with a real key yet.
- Agents work with the app in the simulator. Pairing through a real phone's camera is untested, and it needs an invite code.
- Sync between a real iPhone and a real Apple Watch is untested.

If you try one of the untested parts, please [open an issue](https://github.com/smiljanic94/workfreak/issues) and say how it went.

## Find your way around

| Folder | What it is | Built with | Read first |
| --- | --- | --- | --- |
| `apps/ios` | iPhone app, watch app and widgets | SwiftUI, SwiftData, HealthKit | [README](apps/ios/README.md) |
| `apps/web` | The website | Next.js | [README](apps/web/README.md) |
| `server` | Holds the API key for people with an invite code, sets daily limits, passes encrypted data along | Node, Postgres | [README](server/README.md) |
| `mcp` | Lets an agent on your computer read and log your day | Node, MCP | [README](mcp/README.md) |

Each folder installs, builds and tests on its own. There is no root `package.json`, so you only need the tools for the part you are working on.

More to read:

- [Design system](docs/design-system.md): how the app looks, moves and talks, and why
- [Encrypted mailbox](docs/mailbox.md): the protocol between the phone, the server and your computer
- [Deploying](docs/deploy.md): your own server and website
- [Development notes](docs/sr/ios-dnevnik-razvoja.md), in Serbian: how the iPhone app was built, step by step

Code comments are in Serbian, because that is the language the app is written in first. READMEs and commit messages are in English.

## Contributing

Bug reports, ideas and pull requests are welcome. Start with [CONTRIBUTING.md](CONTRIBUTING.md). Report security problems privately, as [SECURITY.md](SECURITY.md) describes.

## License

[MIT](LICENSE). The App Store badge in `apps/web/public` belongs to Apple.

The app gives estimates, not medical advice. Ask a doctor or dietitian before a big change in how you eat or train.
