# App Store listing

Paste this into App Store Connect. The guidelines it follows were read on December 30, 2026. Check the character limits again after every change.

## Text

| Field | Limit | Value |
| --- | --- | --- |
| Name | 30 | `Workfreak` |
| Subtitle | 30 | `Feel good about today` |
| Primary category | | Health & Fitness |
| Secondary category | | Food & Drink |
| Price | | Free, no in-app purchases |
| Copyright | | `2026 WORKFREAK LLC` |
| Support URL | | `https://www.workfreak.me/en` (the footer shows support@workfreak.me) |
| Marketing URL | | `https://www.workfreak.me/en` |
| Privacy policy URL | | `https://www.workfreak.me/en/privacy` |

**Promotional text** (170)

```text
End your workday knowing you did something for yourself too. Meals, workouts, sleep and schedule in one free app. Your log lives on your phone, with no account.
```

**Keywords** (100)

```text
calorie,protein,meal,photo,workout,gym,sets,habit,steps,sleep,planner,weight,diet,coach,food,log
```

**Description** (4000)

```text
End your workday knowing you did something for yourself too.

Workfreak puts meals, workouts, sleep, habits and free time in one place. It is free and open source, and there is no account.

TODAY
See what you ate, what is left, your steps and last night's sleep on one screen. Tap a card for the details.

MEALS
Type a meal, repeat one you eat often, or take a photo and let the assistant estimate it. It gets things wrong, so check the numbers before you save.

WORKOUTS
Every exercise shows last time's weight and an animation. If the equipment is taken, swap it. You can also put together your own workouts.

APPLE WATCH
Tick off sets on your wrist. The watch times your rest and shows your heart rate.

SCHEDULE
Workfreak finds the free slots in your calendar, so you can see where a workout fits.

HABITS AND A WEEKLY REVIEW
Pick up to three habits. Once a week you see what got in the way and choose one thing to work on.

AN ASSISTANT, IF YOU WANT ONE
Tell it "I had chicken, rice and a salad" and it logs the meal. The assistant needs your own API key from Anthropic or OpenAI, which those companies charge for, or an invite code. Everything else works without it.

YOUR DATA
Your log is on your phone. The assistant gets nothing until you connect it and agree, and the app names the company that receives your data. You can export or delete everything in Account.

Workfreak reads steps, energy burned, workouts, weight, sleep, heart rate, heart rate variability and cardio fitness from Apple Health, if you allow it. The watch app saves your workouts there.

Workfreak is for adults. It is not a medical device, and its numbers are estimates. The app names the source of each formula. Talk to a doctor before you change how you eat or train, above all if you are pregnant, have a health condition or have had an eating disorder.

In English, German, Spanish, French and Serbian. Needs iOS 17. The watch app needs watchOS 10.
```

App Store Connect has no Serbian. Add the other languages later; English shows everywhere until then.

## Age rating

Workfreak is for people aged 18 and over, so choose the higher rating of 18+ at the end, whatever the questionnaire works out. Answer it truthfully:

- Health or wellness topics: yes. The app gives calorie and workout plans.
- Medical or treatment information: infrequent. It explains formulas and recommendations and names their sources.
- Alcohol, tobacco or drug references: infrequent. A habit can count drinks or cigarettes to cut down.
- User-generated content shared with others, messaging between people, ads, gambling, unrestricted web access: no.
- An AI assistant that writes free text: yes, if the questionnaire asks.

If App Store Connect asks whether this is a regulated medical device, the answer is no.

## App privacy

These answers match `PrivacyInfo.xcprivacy` and the privacy policy. When one changes, change all three.

- Collect data: yes. Tracking: no. Everything below is linked to the person and used only for app functionality.
- Contact info: name (the name on an invite code)
- Health and fitness: health, fitness
- User content: photos or videos, other user content (messages, meals, notes)
- Usage data: product interaction (messages per day on our server)
- Other data: other data types (goals, busy and free hours)

## Other questions

- Export compliance: `ITSAppUsesNonExemptEncryption` is `false`, so App Store Connect should not ask.
- Content rights: no third-party content.
- EU trader status: the account holder has to answer this for WORKFREAK LLC.
- Do not turn on Mac or Apple Vision Pro availability for the first version. Nobody has tested it.

## Review notes

Choose "Sign-in required: no". Put the API key and the invite code only in App Store Connect, never in this repository. Replace the two placeholders before you submit.

```text
Workfreak needs no account and no sign-in. On first launch, go through four setup steps and choose "Continue without the assistant, with manual entry". Meals, workouts, habits, schedule and Apple Health all work without it.

1. ASSISTANT (optional)
Open Account (top right) > Assistant, turn on the consent for Anthropic and paste this key:
[API KEY]
The key is ours, has a spending limit and works during review. People bring their own key from Anthropic or OpenAI and pay that company directly. We do not sell keys, access or digital content, and nothing in the app links to a purchase.

2. INVITE CODE (optional)
The same screen accepts an invite code. It connects the assistant through our server. We give codes free of charge to a small number of friends and family members, to limit our costs. A code unlocks nothing that is paid for. It works once:
[INVITE CODE]

3. AGENTS (optional)
Account > Agents pairs the phone with a program on the person's own computer by QR code. The copy it reads is encrypted on the phone and our server cannot read it. It needs the invite code above. The source and the setup guide are at https://github.com/smiljanic94/workfreak/tree/main/mcp

4. HEALTH DATA AND AI
Nothing goes to an AI company until the person turns on consent, which names the company and lists the data. Consent is separate for each company and can be withdrawn in Account.

5. APPLE HEALTH
The iPhone app only reads from Health, after the person taps the button to connect it. The watch app saves workouts.

6. CALORIES
The plan uses the Mifflin-St Jeor equation. Sources are in Account > Where the numbers come from. A plan that would go below 1,200 kcal a day for women or 1,500 for men stops there unless the person confirms they are under a doctor's care. It never goes below 800.

7. DELETION
Account > Delete all data removes everything on the phone. Disconnecting the assistant deletes the account on our server.

8. BACKGROUND REFRESH
Used to update today's numbers for reminders and widgets.

The app is for iPhone and also opens on iPad. Support: support@workfreak.me
```

## Before you press Submit

1. Upload a Release build from `main` and test it through TestFlight on a real iPhone and Apple Watch.
2. Try the review key and a fresh invite code in that build.
3. Create the invite code with a long enough life. Codes expire after 7 days unless `INVITE_DAYS` says otherwise.
4. Open the privacy policy from a phone that has never visited the site. Vercel must not show a bot check.
5. After approval, set `NEXT_PUBLIC_APP_STORE_URL` in Vercel.
