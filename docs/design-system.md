# Design system

How Workfreak looks, moves and talks, so that something new feels like it was always there. Read the first two sections before you change a screen. Use the rest as a reference.

![Colors, type, corners and components of the Workfreak app](design/design-system.png)

The code is the source. Colors are in [`Common/Theme.swift`](../apps/ios/Common/Theme.swift), and text styles, corners and spacing in [`Common/Style.swift`](../apps/ios/Common/Style.swift). If this page and the code disagree, trust the code and fix this page in the same pull request.

## The short version

1. **Nothing jumps.** Numbers, rows and buttons change where they stand. Reserve the space before the data arrives.
2. **A number says what it is.** Show the value, the unit and the period: "7.6 h, last night". In an open card, also say who measured it. A number that is missing because nothing measures it says so, and never shows as zero.
3. **Detail grows out of what you tapped.** An open card keeps the same icon and number, and adds to them.
4. **Dark is the assistant, light is your day.** The page lies on top of the chat and lifts to show it.
5. **Orange is the assistant.** One orange button, always at the far right.
6. **Icons for navigation, words for answers.** If a tap changes a record and the icon isn't obvious, write the word.
7. **Every gesture has a button.** A swipe is a shortcut, never the only way.
8. **Choose for the person, and let them change it.** Read from Apple Health, pick the likely answer, keep it editable.

## Before you add something

- [ ] Does it belong to one of the four pages, to Account or to the assistant? There is no fifth page.
- [ ] Can an existing component do it? See [Components](#components).
- [ ] Does `python3 apps/ios/check-design.py` pass? See [The check](#the-check).
- [ ] Do you need a new color, text style or corner? Add one only when it has a new meaning, in the same place as the others.
- [ ] Does it look right with no data, with a lot of data and with the longest text in all five languages?
- [ ] Does anything move when the data arrives, or when you tap?
- [ ] Can you reach every action without a gesture?
- [ ] Does VoiceOver read every icon and number? Is the touch area at least 44 pt?
- [ ] Is the text in `L("…")`, with translations in all four files in `Common/Lang`?
- [ ] Is there a screenshot in the pull request, with made-up numbers?

## Color

| Name | Value | Use |
| --- | --- | --- |
| `ground` | `#F2EFE9` | Page background, quiet buttons and number boxes on a white card |
| `card` | `#FFFFFF` | Cards and tiles |
| `ink` | `#071952` | Text, icons, primary buttons, the selected state, the assistant's layer |
| `muted` | `#5A6283` | Captions, units, hints |
| `accent` | `#F0894A` | The assistant |
| `peach`, `peachSoft` | `#F7D8BF`, `#FBEADC` | Food: the card and the rows inside it. In the chat, what the person said |
| `peachInk` | `#4A5380` | Secondary text on peach |
| `sky` | `#D3E4EE` | Weight and training |
| `skyInk` | `#5F93AD` | Lines and marks on white in the training color, where `sky` is too light: weight on the progress graph, past weeks |
| `sage` | `#DCE7CC` | Sleep, finished things, what the assistant saved |
| `butter` | `#F4E7B4` | Walking |
| `lilac` | `#E7D9EE` | Account, bedtime, what the assistant remembers |
| `good`, `bad` | `#4C9F68`, `#C93B2E` | Habits. `bad` is also for errors and deleting |
| `goodInk` | `#2C6E3F` | Green text on white, where `good` is too light |
| `darkTile` | `#172E76` | Boxes and buttons on `ink` |
| `navIdle` | `#97A1C8` | Idle icons on `ink`, empty dots and dashed outlines |
| `suggestionMuted`, `suggestionBody` | `#B9C1DE`, `#E3E7F4` | Labels and text on `ink` |

- Never use pure black for text or surfaces. The one place for black is the dimming behind an open card, at 40 percent (`DetailDim`).
- A pastel has a job. Reuse the one that matches the meaning. Don't pick one because it looks nice next to its neighbor.
- The meal editor is the one place where pastels only tell things apart: protein `sky`, carbs `butter`, fat `sage`.
- One large pastel card carries a page. Small tiles may use their own pastel. Everything else stays on `card`.
- `accent` is a fill with `ink` on it, not a text color. Apart from the assistant, it is only a thin mark for "now" or "look here", like the outline on today. The watch has no assistant screen, so there it marks Start.
- `good` means it didn't happen or it is done. `bad` means it happened. A day without a habit you want to keep is empty, not red, because the week is what counts. Meals, weight and training never turn red.
- Color is never the only sign. Pair it with a check mark, a shape or a word. A connection is a dot below the mark when it works, a badge above when it needs a tap, and a line through the mark when it is missing.
- `muted` on `peach` and `lilac` is just under the 4.5:1 contrast that small text needs. On peach use `peachInk`.

## Type

The app uses the system font. Pick a style by what the text is, not by its size: `.font(.app(.body))`. Icons take their size from the circle or row they stand in: `.font(.symbol(18, .bold))`. The website uses Plus Jakarta Sans.

| Style | Size, weight | Use | Example |
| --- | --- | --- | --- |
| `hero` | 52 heavy | The one number a page is about | 2,150 |
| `big` | 40 heavy | A number you set or follow on its own card: the scale, food eaten today | 1,250 |
| `number` | 30 heavy | The main number of a card or an editor, and the title of a setup step | 78.4 kg |
| `title` | 22 heavy | A number in a field that you change | 120 g |
| `heading` | 20 heavy | The page name, the title of a sheet, a total in a row | Today |
| `card` | 17 heavy | A card title, a question, a button that logs something | Alcohol today? |
| `button` | 17 bold | The main button, and a name being typed | Save 540 kcal |
| `strong` | 16 heavy | A value in a number box, the name of an item in a list | 72 bpm |
| `value` | 15 heavy | A value on a tile, a smaller title, a button inside a card | 7.6 h |
| `medium` | 15 semibold | Emphasized text in a row, and the unit next to a large number | Omelette and bread |
| `reading` | 15 regular | Text people read for longer: the chat, an introduction, a text field | How am I doing today? |
| `action` | 14 bold | A small button, a choice, a number in a row | Try again |
| `body` | 14 regular | An explanation | Total sleep last night, without time awake. |
| `label` | 13 semibold | The name above a field or a group, the second line of a title | Suggestion for your next meal |
| `note` | 13 regular | A smaller remark | You can change all of this later. |
| `captionStrong` | 12 semibold | A short name next to a value | Protein |
| `caption` | 12 regular | The label in a number box | 7-day average |
| `micro` | 11 semibold | The smallest text: unit, day, period. Nothing smaller | last night |

- Make things important with weight before size.
- 11 is the smallest text. Below that there are only symbols.
- Use `.monospacedDigit()` and `.contentTransition(.numericText())` on numbers that change.
- Give a one-line text `.lineLimit(1)` with a `.minimumScaleFactor`. German and French are longer than Serbian.

## Space, corners and depth

- `Space.page` (18) from the screen edge, `Space.cards` (12) between cards, `Space.row` (8) between things in a row. Inside a card use 2, 4, 6, 8, 10, 12, 14 or 16.
- Corners are always `style: .continuous`. The bigger the surface, the rounder:

| `Radius` | Corner | Where |
| --- | --- | --- |
| `bar` | 8 | A bar in a chart |
| `thumb` | 14 | Thumbnail |
| `box` | 16 | Number box, field, day |
| `row` | 18 | Row inside a card |
| `bubble` | 20 | Chat message |
| `tile` | 22 | Tile, list row, assistant card |
| `card` | 26 | Full-width card |
| `hero` | 28 | The main cards: intake, suggestion, week |
| `open` | 30 | A card that is open above the page |
| `page` | 40 | The bottom edge of the page |

Buttons, the header and progress marks are a `Capsule`.

- Shadows are soft and tinted. A card uses `Theme.shadow, radius: 14, y: 8`, a tile `radius: 8, y: 5`, the peach card `Theme.peachShadow, radius: 13, y: 10`.
- Separate things with space or a fill, not with borders or lines. A dashed outline means "not there yet": an empty place, or a proposal waiting for a yes.

## Motion and touch

| When | Animation |
| --- | --- |
| A choice or an answer | `.snappy(duration: 0.2)` |
| Most changes | `.snappy(duration: 0.25)` |
| Changing the page, a card changing size | `.snappy(duration: 0.3)` |
| A tile opens, then closes | `.spring(duration: 0.5, bounce: 0.24)`, `.spring(duration: 0.42, bounce: 0.1)` |
| The page behind it dims | `.easeOut(duration: 0.28)` |

- Motion shows where something came from. A card grows from its tile, and the page lifts off the chat. Things from the orange button unfold from right to left.
- An open card stays between the header and the bottom edge of the page, on every screen size. When it is taller than that room, its content scrolls inside it; the card never slides under the header or the bottom bar.
- When Reduce Motion is on, show the final state. Read `accessibilityReduceMotion` in any view that moves on its own.
- Every action has a haptic from `Haptics`: `tap` opens something, `press` starts the assistant or completes a swipe, `select` changes a choice, `success` saves, `warning` deletes or reports a failure.
- A deleted item can come back. Show undo instead of asking "are you sure?". Ask first only when it can't be undone, like deleting a whole workout, an API key or all data.

## Components

Reuse these before you write a new one. Paths are inside `apps/ios/Workfreak`.

| Component | Use it for | Code |
| --- | --- | --- |
| `PageHeader` | The page name and the account button, floating over the content. On Today, the three connection marks sit between them. Nothing else goes there | `App/ContentView.swift` |
| `LinkMark`, `LinksCard` | What is connected: Apple Health, the watch and the assistant. A dot below means connected, a badge above needs one tap, a line through the mark means no connection. The card grows out of the marks and offers one button per row when something is missing | `Features/Today/Links.swift` |
| `IntakeHead` | Eaten against the goal, with what is left in a white box on the right. In the open card the buttons take that place, so the same number sits in a white capsule under the day line | `Features/Today/TodayView.swift` |
| `DayLine`, `EventStrip` | Today as one line in the intake card: what happened, a tick for now, and what comes next as an empty circle. The open card steps through the events with two arrows | `Features/Today/DayLine.swift` |
| `BottomBar` | Four pages and the orange button. Icons only. The orange button shrinks under the finger; a tap unfolds the assistant's modes, and holding it unfolds them under the finger, so you slide to one and let go, the same way as a page's quick actions. Letting go in place starts voice | `App/BottomBar.swift` |
| Metric tile | One number from Apple Health: icon, value with unit, period, and seven small marks for the week. Without a watch, a missing number says "no watch" on a dashed tile and opens the connections | `Features/Today/TodayView.swift`, `tileFace` |
| `HabitFace` | A habit this week: dots for less of something, bars for more of it | `Features/Habits/HabitViews.swift` |
| `MetricCard` | A tile that has opened. Icon on the left, buttons on the right, close last. Detail comes in three steps: a range, a tap on a bar, then one line that says what it means and who measured it | `Features/Today/TodayView.swift` |
| `RangePicker`, `DepthBars` | 7 days, 4 weeks, and 13 weeks or the plan. Tapping a bar turns the three number boxes into that day or week, and the tile face shows its number. A week still to come is a dashed outline up to the planned weight | `Features/Today/MetricDepth.swift` |
| `WeekBars` | Seven days, today in `ink`, where nothing can be picked | `Features/Today/TodayView.swift` |
| `DetailStats` | Up to three numbers with labels, and a note under each when it needs a time or a period | `Features/Today/TodayView.swift` |
| `PulseStats` | Lowest, average and highest heart rate, with the time under each | `Features/Today/TodayView.swift` |
| Set row | The sets of an exercise: the next one is a wide button that says "Log set 2", done ones are `sage`, later ones are pale | `Features/Training/TrainingView.swift`, `setButton` |
| `ProgressCard`, `ProgressLayer` | Strength next to weight over eight weeks, the main lifts, workouts per week. Tapping a lift changes the graph in place, so the card keeps its size | `Features/Training/TrainingProgress.swift` |
| `SessionCard` | A finished workout from the watch: time, the strongest set so far, heart rate with a graph, sets and weight compared with last time | `Features/Training/TrainingView.swift` |
| `DetailRoundButton` | An icon button in a card: a 36 pt circle in a 44 pt touch area | `Features/Today/TodayView.swift` |
| Answer buttons | Logging a yes or no, or that something is done. Words, in the color of the mark they leave | `Features/Habits/HabitViews.swift`, `answerButton` |
| Primary button | The one main action: an `ink` capsule, 54 pt tall, at the bottom | `Features/Meals/MealEditor.swift`, `saveBar` |
| `DayStrip` | Choosing today or one of the seven days before it | `Shared/DayStrip.swift` |
| `SwipeRow` | A row with shortcuts. Each one also needs a button | `Shared/SwipeRow.swift` |
| Suggestion card | What the assistant advises now. The only dark card on a main page. It advises and never logs | `Features/Today/TodayView.swift`, `suggestionContent` |
| `WeekCard` | The weekly review in the chat: the weight, the one thing that held it back and the days it shows on, one deal for next week, or for the days left when the week has already started. While a week runs, its deal can be undone here. All numbers are behind a tap | `Features/Assistant/WeekCard.swift` |
| `NoticeCard` | Takes the suggestion's place on home when a weekly review is ready or a deal is due today. Tapping it opens the chat | `Features/Assistant/WeekCard.swift` |
| Assistant card | What the assistant saved or proposes in the chat. Edit on the left, main action on the right | `Features/Assistant/AssistantView.swift`, `cardView` |
| `settingsCard` | A group of settings in Account and in setup | `Features/Account/ProfileViews.swift` |
| `settingsChoice` | One of two to four options. The chosen one is `ink` | `Features/Account/ProfileViews.swift` |
| `DayPlanSheet` | Wake-up and workout time. Opens from the tiles on Schedule. Empty means the app assumes nothing | `Features/Schedule/DayPlanSheet.swift` |
| `ConnectHealth` | Asks for Apple Health. Shown in an open tile and in Account, only to people who haven't been asked. The app never opens Apple's sheet on its own | `Shared/ConnectHealth.swift` |
| `SourcesCard` | The source behind each health number. Shown under the plan and in Account. Change it together with the formulas in `Plan` | `Features/Account/SourcesCard.swift` |

### Reminders

Every reminder is one short question that people answer with a button, without opening the app. The texts are in `Features/Account/Reminders.swift` and the buttons in `Features/Account/ReminderAnswers.swift`.

- Ask, don't report. "Did you train today?", not "Workout not done yet". No blame, exclamation marks or emoji.
- Add a question only when the answer changes something. "Tired" picks an easier workout.
- In Serbian, Spanish and French, choose words that don't depend on the person's gender.
- At most three a day. Reminders people asked for, such as habits, always stay and take up that room.
- After an answer, don't ask about the same thing again that day.
- Two or three buttons, one or two words each.

### Icons

Use SF Symbols, semibold or bold. No emoji and no other icon sets. One icon means one thing everywhere: plus adds, check confirms, the arrow back undoes, x closes, i explains and changes nothing.

### Loading, empty and failed

- While data loads, show "–" in the same place and size. No spinner over a page. A small one inside the photo or button that is working is fine.
- When the assistant is thinking, its own icon pulses or three dots show in the chat.
- An empty place says what to do: a dashed button that adds the first one.
- When something fails, say what happened and what to do next. Keep what the person typed.

## Words

- Serbian is the source, in Latin script. Talk to one person, informally ("ti"). German and French are often longer, so check them in the app too.
- Be firm about the plan, never about the person. No blame, and no praise for its own sake.
- Lead with the answer and use the person's numbers. Write "You still need 100 g of protein", not "Watch your protein intake".
- Keep it short: one to three words on a button, one line for a hint. The assistant answers in 10 to 50 words (`AssistantWriting`).
- Warn, don't forbid. Say what a choice costs and let the person decide. The one exception is a plan under 1,200 kcal for women or 1,500 for men: it waits until the person confirms they are under a doctor's care.
- No emoji, no exclamation marks, no slogans.
- Format numbers, dates and times with `Fmt`, so every language gets its own.

## Widgets and the watch

- A widget is a smaller piece of the same system, with the same colors and marks. iOS can take the color away, so also tell states apart by shape. `Plate` handles the backgrounds.
- During a workout the current heart rate is the largest number after the weight, on every page. Lowest, average and highest belong to the end.
- The watch shows one thing at a time on black, in the same colors. The main action is a wide capsule at the bottom. Check 40 mm and 46 mm.
- Anything the Digital Crown does also has buttons.

## The website

The website in `apps/web` uses the same colors, listed at the top of `app/globals.css`. Its page background is a little lighter than `ground`. Show the real app in pictures, with made-up numbers.

## The check

`python3 apps/ios/check-design.py` lists every line that goes around the system: a color that isn't in `Theme`, a text size or a corner written as a number, a corner that isn't continuous, an odd spacing step, text without `L("…")`. It needs nothing but Python 3, and it runs on every pull request that changes the app.

If a line needs an exception, say why at its end, and the check skips it:

```swift
HStack(spacing: 46) { // mimo sistema: razmak između stopala na vagi
```

The check reads code, not screens. It can't tell whether a color fits the meaning or whether something jumps, so look at the screen too.

## Known gaps

These are open, and help is welcome. Open an issue first.

- **Larger text.** Sizes are fixed, so the text size set in iOS changes nothing in the app.
- **Dark mode.** There is one light theme.
- **The watch and the widgets.** They use the colors, but not the text styles and corners from `Style.swift` yet.
- **Contrast.** White on `good` is 3.3:1. Keep text on it at 17 heavy, with a check mark.
