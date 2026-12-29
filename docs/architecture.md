# How Workfreak fits together

The iPhone holds the original data. The server passes messages along and counts them, but it never stores what they say. For agents it stores an encrypted copy that it can't read.

## The assistant in the app

```mermaid
flowchart TD
    watch["Apple Watch<br/>logs sets"]
    health["Apple Health<br/>and Calendar"]
    phone["<b>iPhone app</b><br/>original data"]
    server["Workfreak server<br/>adds the API key,<br/>stores no messages"]
    own["Claude or OpenAI"]
    claude["Claude"]

    watch <--> phone
    health -->|read only| phone
    phone <-->|invite code| server
    phone <-->|your own key| own
    server <--> claude
```

You ask on the iPhone, and the app sends your message with the numbers it needs.

- **With an invite code**, the server adds the API key, passes the message to Claude and forgets it. The message is readable while it passes through.
- **With your own API key**, the app skips our server and talks to the company the key is from, Anthropic or OpenAI. You can type the key on the phone, or turn it into a QR code at [workfreak.me/key](https://www.workfreak.me/en/key) and scan it. That page doesn't send the key anywhere.

If you talk instead of typing, Apple turns the speech into text, and the recording may go to its servers.

The iPhone app only reads Apple Health. The watch app saves the workouts you do on it there.

## Your own agents

```mermaid
flowchart TD
    phone["<b>iPhone app</b><br/>original data"]
    mailbox["Mailbox on our server<br/>can't open the copy"]

    subgraph computer["Your computer"]
        mcp["Workfreak MCP<br/>has the shared key"]
        agent["Claude Code or<br/>another MCP agent"]
    end

    model["The company that<br/>runs the agent's model"]

    phone <-->|encrypted| mailbox
    mailbox <-->|encrypted| mcp
    mcp <--> agent
    agent <--> model
```

You scan a QR code once, which gives the phone and your computer a shared key. The phone leaves an encrypted copy of your day in the mailbox, and the MCP program on your computer decrypts it for your agent. A meal the agent logs goes back the same way and reaches the app the next time you open it. The server never gets the key.

## Who can read it

In both cases, the company whose model answers receives what the model reads.

The encryption and the routes are described in [mailbox.md](mailbox.md).
