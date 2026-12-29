# Workfreak MCP

Lets an agent on your computer, such as Claude Code, read your day from Workfreak and log meals and sets. It runs on your computer and needs Node 20 or later.

The iPhone keeps the original data and shares an encrypted copy through the [server](../server/README.md), which has no key for it. This program holds the key and decrypts the copy here. [docs/mailbox.md](../docs/mailbox.md) describes how.

Pairing needs an iPhone app version with Account, Agents, and an invite code for the server. Whoever runs the server gives you its address together with the code.

## Try it with made-up data

```bash
npm ci
claude mcp add workfreak-demo -- node "$PWD/bin/workfreak-mcp.js" demo
```

Then ask Claude Code something like "What do I have left today?" or "Log a chicken sandwich". The entries disappear when the program stops. Remove it with `claude mcp remove workfreak-demo`.

## Pair with your phone

```bash
node bin/workfreak-mcp.js pair --server https://<server address>
claude mcp add workfreak -- node "$PWD/bin/workfreak-mcp.js"
```

`pair` shows a QR code. On the phone, open Account, Agents, Connect a computer and scan it. The code is the key to your data, so don't share it or take a picture of it. `status` checks the connection. `unpair` deletes the key from this computer and the copy from the server.

## Tools

| Tool | What it does |
| --- | --- |
| `get_day` | meals, totals, what is left, training, notes and shared health numbers for one day |
| `get_history` | one row per day for up to 90 days, with averages |
| `log_meal` | logs a meal. If the same agent repeats the call within two minutes, it isn't added twice. Two agents logging the same meal at the same moment can still add it twice |
| `update_meal`, `delete_meal` | correct or remove a meal |
| `log_sets` | sets how many sets of an exercise are done today |

Agents can't change your weight goal, your plan or the notes about you.

## Privacy

- What an agent reads goes to the company that runs its model.
- On a Mac the key is in the Keychain. Elsewhere it is in `~/.config/workfreak/mailbox`, which only your user can read. In both cases, other programs you run under your user can get to it.
- You choose what to share and whether a computer may make changes on the phone, not here.

## Test

```bash
npm test
swift test/vectors.swift    # on a Mac: compares the encryption with Apple's CryptoKit
```
