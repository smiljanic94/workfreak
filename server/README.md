# Workfreak server

Sits between the iPhone app and the Anthropic API, so people can use the assistant without their own API key. It needs Node 20 or later and Postgres.

- The Anthropic key exists only here.
- Each person redeems a one-time invite code, and their phone gets its own token. The database stores codes and tokens as SHA-256 hashes.
- Each person has a daily limit of 150 messages and 2 million tokens by default, and you can switch one person off without affecting the others.
- One request can carry up to 128 KB of text and four photos. The server refuses documents and tools that Anthropic runs and charges for, such as web search.
- These limits don't cap the total bill. Set a monthly spend limit in the Anthropic Console too.
- The database holds names, message counts, token counts and the emails left on the website. The server never stores or logs message content or photos.
- It can also hold [encrypted mailboxes](../docs/mailbox.md) that it can't open and that aren't linked to a person in the database.

## What gets deleted, and when

At start and every hour the server deletes:

- emails from the website after 12 months
- daily usage after 90 days
- unused invites after 30 days, once they have expired
- mailboxes no phone has used for 14 days

The [privacy policy](https://www.workfreak.me/privacy) promises all four. Change the constants in `src/db.js` and the policy texts together.

Deleting a person doesn't delete their mailbox, because the database doesn't know whose it is. The phone deletes its own with `DELETE /v1/mailbox`.

## Run and test

```bash
docker compose up --build        # server on http://127.0.0.1:8080
curl http://127.0.0.1:8080/health

npm ci
docker compose --profile test up -d --wait test-db
TEST_DATABASE_URL=postgres://postgres:local@127.0.0.1:5434/workfreak_test npm test
```

The tests empty every table in the database they are given, so never point them at a real one. A fake server stands in for Anthropic.

Settings are listed in [.env.example](.env.example). For hosting, see [docs/deploy.md](../docs/deploy.md).

## People

```bash
export WORKFREAK_SERVER=https://<server address>
export WORKFREAK_ADMIN=<ADMIN_SECRET>

scripts/admin.sh pozovi "Ana"       # new invite code, valid once for seven days
scripts/admin.sh pozovi "Ana" 50    # the same, with a limit of 50 messages a day
scripts/admin.sh spisak             # people, usage and unused codes
scripts/admin.sh iskljuci 3         # switch person 3 off
scripts/admin.sh ukljuci 3          # and back on
scripts/admin.sh obrisi-clana 3     # delete person 3 and everything stored about them
scripts/admin.sh prijave            # emails left on the website
scripts/admin.sh obrisi-prijavu 3   # delete signup 3
```

The code is shown once, in the reply to `pozovi`.

## Routes

| Route | Who | What it does |
| --- | --- | --- |
| `GET /health` | anyone | reports that the server is running |
| `POST /v1/redeem` | new person | swaps a code for a token, ten wrong tries an hour per address |
| `POST /v1/waitlist` | anyone | saves an email from the website, ten tries an hour per address |
| `POST /v1/messages` | person with a token | forwards the request to Claude and counts usage |
| `DELETE /v1/member` | person with a token | deletes that person: name, token, invite and usage. Works when they are switched off too |
| `/v1/mailbox` | phone and computer | passes encrypted data between them, see [docs/mailbox.md](../docs/mailbox.md) |
| `POST /admin/invites` | admin | creates an invite code |
| `GET /admin/members` | admin | lists people, usage and unused codes |
| `GET /admin/waitlist` | admin | lists the emails left on the website |
| `DELETE /admin/waitlist/:id` | admin | deletes one of them |
| `DELETE /admin/members/:id` | admin | deletes a person and everything stored about them |
| `POST /admin/members/:id/disable`, `/enable` | admin | switches a person off or on |

Run one instance only. The hourly limits are kept in memory.
