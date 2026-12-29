# How Workfreak fits together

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

The encryption and the routes are described in [mailbox.md](mailbox.md).
