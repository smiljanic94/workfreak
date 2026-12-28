# Security

Workfreak handles meals, workouts, weight and Apple Health data, so please report security problems privately.

## Reporting a problem

Email support@workfreak.me with "Security" in the subject. Do not open a public issue or pull request.

Say what you found, how to repeat it and what someone could do with it. Use made-up data, and leave out real health data, invite codes, tokens and API keys. If you came across someone else's data, stop there and tell us.

You can write in Serbian or English. One person maintains this project, so a reply can take a few days.

## What to test on

Run your own copy: [server/README.md](server/README.md) starts the server and database on your computer, and [mcp/README.md](mcp/README.md) has a demo with made-up data. Please don't test on the server behind workfreak.me. Real people use it.

Fixes go into `main`. Older versions don't get separate fixes.

## What we most want to hear about

- Reading or changing another person's data, or using their access to the assistant
- Getting an API key, a token or the admin secret out of the app, the server or the website
- The server being able to read an encrypted mailbox, or slip in a change that the phone accepts
- The app sending data without consent, or data the [privacy policy](https://www.workfreak.me/privacy) doesn't name
- Getting around the invite code or the daily limit

## What we already know

- Messages to the assistant are readable while they pass through the server. It doesn't store or log them. With your own API key, the app skips the server.
- Other programs you run under your user on a computer can get to the key of a paired phone.
- The server and its host can see when a mailbox is used, from which IP address and roughly how much data it holds. [docs/mailbox.md](docs/mailbox.md) lists the details.
- Debug builds can carry a developer's own API key from `Local.xcconfig`. Release builds don't.
