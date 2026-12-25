# Workfreak

Plan your day, meals and training, with an assistant that works from your own numbers.

| Folder | What it is | Runs on |
| --- | --- | --- |
| `apps/ios` | iPhone app, SwiftUI | iOS 17 or later |
| `apps/web` | Placeholder page for workfreak.me, Next.js | Vercel or any Node host |
| `server` | Holds the Anthropic API key for the iPhone app, lets people in by invite code and enforces daily limits | Any host that runs containers and Postgres |
| `docs` | Deployment guide, and development notes in Serbian | |

Each folder installs, builds and tests on its own. There is no root `package.json`, so you only need the tools for the part you are working on.

The iPhone app keeps meals and training on the phone. There are no accounts or sync yet.

## Start here

- iPhone app: [apps/ios/README.md](apps/ios/README.md)
- Web page: [apps/web/README.md](apps/web/README.md)
- Server: [server/README.md](server/README.md)
- Putting it online: [docs/deploy.md](docs/deploy.md)
