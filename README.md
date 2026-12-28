# Workfreak

Plan your day, meals and training, with an assistant that works from your own numbers.

| Folder | What it is | Runs on |
| --- | --- | --- |
| `apps/ios` | iPhone app, SwiftUI | iOS 17 or later |
| `apps/web` | Landing page for workfreak.me, Next.js | Vercel or any Node host |
| `server` | Holds the Anthropic API key for people with an invite code, enforces daily limits and passes encrypted data between the phone and a computer | Any host that runs containers and Postgres |
| `mcp` | Lets an agent on your computer read and log your day. Has a demo with made-up data that needs no phone | Your computer, Node 20 or later |
| `docs` | Design system, deployment guide, and development notes in Serbian | |

Each folder installs, builds and tests on its own. There is no root `package.json`, so you only need the tools for the part you are working on.

Workfreak is free and open source. Anyone can read the code, run their own copy or contribute.

## Status

Early, version 0.1, and not on the App Store yet. To try the iPhone app, build it in Xcode.

- **Without AI.** You log meals, workouts, habits and weight by hand. This needs no account and no key.
- **With the assistant.** You need your own API key from Anthropic or OpenAI, or an invite code from whoever runs the server. You can paste the key in the app or scan it from your computer at workfreak.me/key.
- **With an agent on your computer.** The iPhone screen, the server and the program are ready and work together in the simulator. Pairing with a real phone's camera hasn't been tested yet. Pairing needs an invite code.

The app is in Serbian, English, German, Spanish and French.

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

## Start here

- iPhone app: [apps/ios/README.md](apps/ios/README.md)
- How it should look and feel: [docs/design-system.md](docs/design-system.md)
- Web page: [apps/web/README.md](apps/web/README.md)
- Server: [server/README.md](server/README.md)
- Agents on your computer: [mcp/README.md](mcp/README.md)
- Putting it online: [docs/deploy.md](docs/deploy.md)
- App Store screenshots and the QR code: [docs/app-store](docs/app-store/README.md)

## Contributing

Bug reports, ideas and pull requests are welcome. Start with [CONTRIBUTING.md](CONTRIBUTING.md). Report security problems privately, as [SECURITY.md](SECURITY.md) describes.

## License

[MIT](LICENSE). The App Store badge in `apps/web/public` belongs to Apple.
