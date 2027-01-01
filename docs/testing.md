# Testing the iPhone app

`apps/ios/testlab.py` runs Workfreak in the simulator as one of eight made-up users. You need a Mac with Xcode 26 or later, about 8 GB of free disk space, and no accounts, keys or server.

```bash
python3 apps/ios/testlab.py users                      # who they are
python3 apps/ios/testlab.py open marko                 # use the app as Marko
python3 apps/ios/testlab.py test                       # run every flow
python3 apps/ios/testlab.py tour klaus --show          # screenshots of every screen, as a page
python3 apps/ios/testlab.py open ana --hour 1          # the same app at 1 in the morning
python3 apps/ios/testlab.py clean                      # delete its simulators and builds
```

The first run creates two simulators named "Workfreak Test" and approves Apple Health in them. On the way it checks that the app asks for Health only after a tap on "Connect Apple Health". Your other simulators are left alone.

`tour` also lists text that is still in Serbian for the other languages, layout warnings, and buttons that seem to ignore the first tap. Check those by hand before you call them a bug.

## Which one to use

- **Fixing a bug or changing logic.** Run the flow that covers it, for example `test testMeal`. If none does, add one.
- **Changing a screen.** Run `tour` for a user who sees that screen, and put the before and after pictures in the pull request. Klaus has the longest words, so run him with `--phone "iPhone 17e"` too.
- **Looking for problems.** `open` a user and try to do what they came for.

## The users

Only Emma, Klaus and Claire want to lose weight. Marko, Ana, Nikola and Sofía keep theirs.

- **Mila**, Serbian. First day, skips every permission, has no assistant. Can she do everything by hand?
- **Marko**, Serbian. Wants walks and three workouts a week between meetings. Health, calendar, reminders and the assistant are on.
- **Ana**, Serbian. Night-shift nurse who eats at 01:30 and sleeps by day. Checks the food day, which ends at 04:00.
- **Nikola**, English. Lifts for strength at a steady weight. Own workout and eight weeks of sets.
- **Sofía**, Spanish. Wants less alcohol and fewer sweets. Back after three weeks away.
- **Emma**, English. 58 to 52 kg in 8 weeks, which stops at 1,200 kcal until she confirms a doctor.
- **Klaus**, German. From 128 kg, behind plan, last weighed 12 days ago.
- **Claire**, French. Reached her goal, deadline passed, cares about privacy.

Each one is a JSON file in [`apps/ios/TestUsers`](../apps/ios/TestUsers/README.md). Days count back from today, so nobody goes stale.

## The flows

These must always work. Each starts from its own user and doesn't depend on the others.

| Flow | User | What must be true |
| --- | --- | --- |
| `testFirstSetup` | Mila | Setup ends without a permission or an assistant, and doesn't come back after a restart |
| `testKeepWeight` | Mila | Choosing "Keep my weight" in setup removes the target weight and the deadline, and Account shows the weight she keeps |
| `testGoalReached` | Claire | Goal and plan says the goal is reached, and one tap switches to keeping the weight |
| `testDayPlan` | Ana | Nothing is assumed about her day until she enters a wake-up and workout time, and both survive a restart |
| `testAssistantKnowsPlan` | Marko, Klaus | The assistant is told the right goal and times, and can switch a person to keeping their weight |
| `testMeal` | Emma | A meal entered by hand is saved with the right calories, survives a restart, and can be deleted |
| `testTrainingSet` | Sofía | A logged set is counted and survives a restart |
| `testPastDay` | Claire | A meal added to yesterday shows on yesterday and not on today |
| `testGoal` | Klaus | A shorter deadline changes the daily calories |
| `testDoctor` | Emma | The plan stops at 1,200 kcal on rest days until she confirms she is under a doctor's care, and goes back there when she takes that back |
| `testErase` | Claire | "Delete all data" returns to first setup and stays there after a restart |
| `testChat` | Sofía | A meal logged in the chat shows on the Meals page, and a server error is visible |
| `testReminders` | Marko | Reminders are questions with buttons. Answering "Tired" picks the easier workout, and a hard day changes tomorrow's question |
| `testAfterMidnight` | Ana | At 1 in the morning, a new meal joins last evening's meals |
| `testHomeDepth` | Marko | The three connection marks open the Connections card, the day line steps through today's events, and the sleep tile opens to four weeks and to one night |
| `testWeightPlan` | Emma | The weight tile shows the plan week by week, and without a watch the sleep tile says so instead of showing nothing |
| `testLineAfterMidnight` | Nikola | At 1 in the morning, last evening's workout is still on the day line |
| `testCardsFit` | Nikola | Every card that opens on Today stays below the header and above the bottom bar, also when it is taller than the room it has |
| `testAssistantButton` | Sofia | Holding the orange button and sliding to the keyboard opens typing, closing takes the keyboard away with the chat (by the close button and by a tap on the page above), and a tap still unfolds the modes |

The tests are in `apps/ios/WorkfreakUITests`. They look for buttons by the Serbian text in the code and translate it with the app's own files, so one test works in all five languages. A missing translation fails the test.

In a new test, tap with the `tap()` helper, which touches a point on the screen like a finger. `element.tap()` sometimes misses a button that works, and then it looks like a bug in the app.

## How it works

- **The user.** The script passes the JSON to a Debug build, which clears the app and writes the user before anything else starts (`Workfreak/Testing/TestUser.swift`). It refuses to run on a real phone, and Release builds don't contain it.
- **The assistant.** Replies are scripted in `Workfreak/Testing/TestAssistant.swift` and never reach the network. Type `#meal`, `#suggest`, `#week`, `#keep`, `#long` or `#error` in the chat to get each kind. `#rules` answers with what the assistant was told about the goal and the day. `#reminders` lists the planned reminders with their buttons, and `#answer morning.low` answers one the way a button on a notification does. The script also blanks the key and the server address from your `Local.xcconfig`.
- **The time.** Tests run at 15:00. `--hour` picks another hour by starting the app in a different time zone, so the minutes stay real. It can't change the day of the week.

## What needs a real iPhone and Apple Watch

Check these by hand before a release:

- Scanning a key and a computer's QR code, and photographing a meal
- Speaking to the assistant
- Steps, sleep, weight and workouts arriving from Apple Health
- Reminders arriving on time, and answering a habit from one
- Answering a habit on the widget
- A set logged on the watch reaching the phone, and the other way around
- The Sunday evening card with the weekly review, on a Sunday

The quality of the assistant's answers also isn't tested here, because the replies are scripted.
