# Workfreak

Plan your day, meals and training, with an assistant that works from your own numbers.

| Folder | What it is | Runs on |
| --- | --- | --- |
| `apps/ios` | iPhone app, SwiftUI | iOS 17 or later |
| `apps/web` | Landing page for workfreak.me, Next.js | Vercel or any Node host |
| `server` | Holds the Anthropic API key for the iPhone app, lets people in by invite code and enforces daily limits | Any host that runs containers and Postgres |
| `mcp` | Lets an agent on your computer read and log your day. Works with made-up data until the iPhone app can pair | Your computer, Node 20 or later |
| `docs` | Deployment guide, and development notes in Serbian | |

Each folder installs, builds and tests on its own. There is no root `package.json`, so you only need the tools for the part you are working on.

Workfreak is free and open source. Anyone can read the code, run their own copy or contribute.

The iPhone app keeps meals and training on the phone. There are no accounts or sync yet.

## How it fits together

The iPhone holds the original data. The server passes messages along and counts them, but it never stores what they say.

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

    health -->|read only| phone
    phone <-->|messages| proxy
    proxy <--> claude
    phone <-->|or your own API key| claude
    site --> signup
    phone <-.->|encrypted| mailbox
    mailbox <-.->|encrypted| mcp
    mcp <-.-> agent
    agent <-.-> claude
```

Solid lines work today. Dotted lines are the agent connection, which is still being built: the server and the program for your computer are ready, the iPhone screen is not.

**The assistant in the app.** You ask on the iPhone, and the app sends your message with the numbers it needs. The server adds the API key, passes the message to Claude and forgets it. The message is readable while it passes through. With your own API key, the app skips our server.

**Your own agents.** You scan a QR code once, which gives the phone and your computer a shared key. The phone leaves an encrypted copy of your day in the mailbox, and the MCP program on your computer decrypts it for your agent. A meal the agent logs goes back the same way and reaches the app the next time you open it. The server never gets the key.

In both cases, Anthropic receives what Claude reads.

The encryption and the routes are described in [docs/mailbox.md](docs/mailbox.md).

## Start here

- iPhone app: [apps/ios/README.md](apps/ios/README.md)
- Web page: [apps/web/README.md](apps/web/README.md)
- Server: [server/README.md](server/README.md)
- Agents on your computer: [mcp/README.md](mcp/README.md)
- Putting it online: [docs/deploy.md](docs/deploy.md)
- App Store screenshots and the QR code: [docs/app-store](docs/app-store/README.md)

## Contributing

Bug reports, ideas and pull requests are welcome. Start with [CONTRIBUTING.md](CONTRIBUTING.md).

## License

[MIT](LICENSE). The App Store badge in `apps/web/public` belongs to Apple.
