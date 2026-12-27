# Encrypted mailbox

Lets an agent on your computer read and log your day without the server being able to read any of it. The program for the computer is in [`mcp`](../mcp/README.md). On the phone it is under Account, Agents.

The iPhone keeps the original data. It leaves an encrypted copy in a mailbox on the server, and a program on your computer picks it up and decrypts it. New entries go back the same way.

## Pairing

The computer makes a random 32-byte secret and shows it as a QR code. The phone scans it. The secret never goes to the server.

The QR code holds `workfreak-pair:1:<secret>:<computer name>`. The secret is base64url without padding, and the name is percent-encoded. The phone then opens the mailbox, and the computer checks every three seconds until it exists.

Both sides derive the same four values with HKDF-SHA256, using an empty salt and the info text `workfreak-mailbox/1/<name>`:

| Name | Bytes | Who knows it |
| --- | --- | --- |
| `id` | 16 | phone, computer |
| `token` | 32 | phone, computer. The server stores its SHA-256 hash |
| `snapshot-key` | 32 | phone, computer |
| `change-key` | 32 | phone, computer |

`id` and `token` are written as base64url without padding. The token alone finds the mailbox, so no ID appears in a web address or in the host's request logs. Each computer gets its own secret, so you can disconnect one without affecting the others.

## Encrypted data

1. Write the value as JSON in UTF-8.
2. Add spaces at the end until the length is a multiple of 4096 bytes. The size then says little about the content.
3. Encrypt with AES-256-GCM and a new random 12-byte nonce.
4. Join the version byte `1`, the nonce, the encrypted text and the 16-byte tag.

The additional authenticated data ties each piece to its place, so the server can't swap one for another:

- Snapshot: `workfreak-mailbox/1/snapshot/<id>`
- Change: `workfreak-mailbox/1/change/<id>/<change id>`

`mcp/test/vectors.json` holds examples that both sides must reproduce. `npm test` in `mcp` checks Node, and `swift test/vectors.swift` checks Apple's CryptoKit.

## What is inside

Dates are `YYYY-MM-DD` and times are `HH:MM`, both in the phone's time zone. `made_at` is ISO 8601 in UTC.

The snapshot, written by the phone:

```json
{
  "made_at": "2026-03-10T11:00:00Z",
  "time_zone": "Europe/Belgrade",
  "read_only": false,
  "goals": { "kcal": 2300, "protein_g": 160 },
  "notes": ["Ne jede ribu"],
  "days": [
    {
      "date": "2026-03-10",
      "meals": [
        { "id": "a1", "time": "09:10", "name": "Ovsena kaša", "kcal": 480, "protein_g": 38, "carbs_g": 58, "fat_g": 10 }
      ],
      "training": {
        "name": "Donji deo",
        "exercises": [
          { "id": "donji/0", "name": "Goblet čučanj", "prescription": "4 × 8", "load": "24 kg", "sets_done": 1, "sets_total": 4 }
        ]
      },
      "health": { "steps": 3100, "sleep_h": 7.2, "weight_kg": 92 }
    }
  ]
}
```

It covers up to 90 days. `training`, `health`, `notes` and `goals` can be missing. Everything inside a meal or an exercise is required. Every ID is text that the phone chooses and that stays the same between snapshots.

A change, written by the computer, has `made_at`, `agent` with the name of the program that asked, and one of these actions:

| `action` | Other fields |
| --- | --- |
| `log_meal` | `date` and a `meal` in the same shape as above. The phone keeps its `id` |
| `update_meal` | `meal_id` and `fields` with only what changes |
| `delete_meal` | `meal_id` |
| `log_sets` | `date`, `exercise_id` and `sets_done`, the total and not an addition |

Until the phone picks a change up, the computer adds it to the snapshot itself, so an agent always sees its own entries.

## Routes

All of them take `Authorization: Bearer <token>`. Opening a mailbox takes the member's token instead.

| Route | Who | What it does |
| --- | --- | --- |
| `POST /v1/mailbox` | phone | opens a mailbox from `token`, ten a day per member |
| `GET /v1/mailbox` | both | returns the snapshot and the waiting changes |
| `PUT /v1/mailbox/snapshot` | phone | replaces the snapshot with `data`, up to 1 MB, and removes the changes listed in `applied`. Needs a `revision` that grows with every save. An older one gets a 409 and changes nothing |
| `POST /v1/mailbox/changes` | computer | adds a change from `id` and `data`, up to 8 KB. Sending the same `id` again adds nothing |
| `DELETE /v1/mailbox` | both | deletes the mailbox and everything in it |

A mailbox holds up to 200 waiting changes, and the server holds up to 500 mailboxes. A mailbox stops working 14 days after the phone last opened or saved to it, and the server deletes it within an hour of that. The phone must save now and then even when nothing changed.

## What the phone must check

- Refuse changes from a computer that was paired as read-only. The computer refuses them too, but only the phone's check counts.
- Check every number, date and name in a change before saving it, and skip a change whose meal or exercise no longer exists.
- Remember the IDs of applied changes and skip repeats. The server could send an old one again. The app also skips changes made more than 15 days ago, so it can forget old IDs.
- Put the time in the snapshot, so the computer can tell when it is old.

## What the server can see

- The size of the data in 4 KB steps, the change IDs and the revision number.
- When the phone saves, when changes arrive and how often the computer checks.
- The IP address of each request. The hosting company can keep it in its own logs with the time and the route. The same address also calls the assistant, so those logs could tie a person's phone to mailbox use.

The database has no link between a mailbox and a person. The server keeps only how many mailboxes each member opened that day, in memory. Someone who changed the server code could record more.

Because of that, switching a person off stops them from opening mailboxes but doesn't close the ones they have. Those last as long as the phone keeps saving.

An agent passes what it reads to the company that runs its model. Encryption doesn't cover that step.
