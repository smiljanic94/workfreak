# Design system

How Workfreak looks, moves and talks, so that something new feels like it was always there. Read the first two sections before you change a screen. Use the rest as a reference.

![Colors, type, corners and components of the Workfreak app](design/design-system.png)

The code is the source. Colors are in [`Common/Theme.swift`](../apps/ios/Common/Theme.swift), shared by the iPhone app, the watch app and the widgets. If this page and the code disagree, trust the code and fix this page in the same pull request.

## The short version

1. **Nothing jumps.** Numbers, rows and buttons change where they stand. Reserve the space before the data arrives.
2. **A number says what it is.** Show the value, the unit and the period: "7.6 h, last night".
3. **Detail grows out of what you tapped.** An open card keeps the same icon and number, and adds to them.
4. **Dark is the assistant, light is your day.** The page lies on top of the chat and lifts to show it.
5. **Orange is the assistant.** One orange button, always at the far right.
6. **Icons for navigation, words for answers.** If a tap changes a record and the icon isn't obvious, write the word.
7. **Every gesture has a button.** A swipe is a shortcut, never the only way.
8. **Choose for the person, and let them change it.** Read from Apple Health, pick the likely answer, keep it editable.

## Before you add something

- [ ] Does it belong to one of the four pages, to Account or to the assistant? There is no fifth page.
- [ ] Can an existing component do it? See [Components](#components).
- [ ] Are all colors from `Theme`? Add a new one only when it has a new meaning.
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
| `peach`, `peachSoft` | `#F7D8BF`, `#FBEADC` | Food: the card and the rows inside it |
| `peachInk` | `#4A5380` | Secondary text on peach |
| `sky` | `#D3E4EE` | Weight and training |
| `sage` | `#DCE7CC` | Sleep, finished things, what the assistant saved |
| `butter` | `#F4E7B4` | Walking |
| `lilac` | `#E7D9EE` | Account, bedtime, what the assistant remembers |
| `good`, `bad` | `#4C9F68`, `#C93B2E` | Habits only |
| `darkTile` | `#172E76` | Boxes and buttons on `ink` |
| `navIdle` | `#97A1C8` | Idle icons on `ink`, empty dots and dashed outlines |
| `suggestionMuted`, `suggestionBody` | `#B9C1DE`, `#E3E7F4` | Labels and text on `ink` |

- Never use pure black for text or surfaces. The one place for black is the dimming behind an open card, at 40 percent (`DetailDim`).
- A pastel has a job. Reuse the one that matches the meaning. Don't pick one because it looks nice next to its neighbor.
- One large pastel card carries a page. Small tiles may use their own pastel. Everything else stays on `card`.
- `accent` is a fill with `ink` on it, not a text color. Apart from the assistant, it is only a thin mark for "now" or "look here", like the outline on today. The watch has no assistant screen, so there it marks Start.
- `good` means it didn't happen or it is done. `bad` means it happened. A day without a habit you want to keep is empty, not red, because the week is what counts. Meals, weight and training never turn red.
- Color is never the only sign. Pair it with a check mark, a shape or a word.
- `muted` on `peach` and `lilac` is just under the 4.5:1 contrast that small text needs. On peach use `peachInk`.

## Type

The app uses the system font through `.font(.system(size:weight:))`. The website uses Plus Jakarta Sans.

| Role | Size, weight | Example |
| --- | --- | --- |
| Main number of a page | 52 heavy | 2,150 |
| Main number of an open card or editor | 34 heavy, 30 in Account | 78.4 kg |
| Page name | 19 heavy, tracking −0.3 | Today |
| Card title, question, answer button | 17 heavy | Alcohol today? |
| Primary button | 17 bold | Save 540 kcal |
| Value in a number box | 16 heavy | 72 bpm |
| Value on a tile | 15 heavy | 7.6 h |
| Text | 14 regular, 15 in the chat | |
| Label, second line | 13 semibold | |
| Label in a number box | 12 regular | 7-day average |
| Unit, day, period | 11 semibold or bold | last night |

- Make things important with weight before size.
- 11 is the smallest text. Below that there are only symbols.
- Use `.monospacedDigit()` and `.contentTransition(.numericText())` on numbers that change.
- Give a one-line text `.lineLimit(1)` with a `.minimumScaleFactor`. German and French are longer than Serbian.

## Space, corners and depth

- 18 from the screen edge, 12 between cards, 8 between things in a row, 6 between the four metric tiles, 14 or 16 inside a card.
- Corners are always `style: .continuous`. The bigger the surface, the rounder:

| Corner | Where |
| --- | --- |
| 14 | Thumbnail |
| 16 | Number box, field, day |
| 18 | Row inside a card |
| 20 | Chat message |
| 22 | Tile, list row, assistant card |
| 26 | Full-width card |
| 28 | The main cards: intake, suggestion, week |
| 30 | A card that is open above the page |
| Capsule | Buttons, the header, progress |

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
- When Reduce Motion is on, show the final state. Read `accessibilityReduceMotion` in any view that moves on its own.
- Every action has a haptic from `Haptics`: `tap` opens something, `press` starts the assistant or completes a swipe, `select` changes a choice, `success` saves, `warning` deletes or reports a failure.
- A deleted item can come back. Show undo instead of asking "are you sure?". Ask first only when it can't be undone, like deleting a whole workout, an API key or all data.

## Components

Reuse these before you write a new one. Paths are inside `apps/ios/Workfreak`.

| Component | Use it for | Code |
| --- | --- | --- |
| `PageHeader` | The page name and the account button, floating over the content. Nothing else goes there | `App/ContentView.swift` |
| `BottomBar` | Four pages and the orange button. Icons only | `App/BottomBar.swift` |
| Metric tile | One number from Apple Health: icon, value with unit, period | `Features/Today/TodayView.swift`, `tileFace` |
| `HabitFace` | A habit this week: dots for less of something, bars for more of it | `Features/Habits/HabitViews.swift` |
| `MetricCard` | A tile that has opened. Icon on the left, buttons on the right, close last | `Features/Today/TodayView.swift` |
| `WeekBars` | Seven days, today in `ink` | `Features/Today/TodayView.swift` |
| `DetailStats` | Up to three numbers with labels | `Features/Today/TodayView.swift` |
| `DetailRoundButton` | An icon button in a card: a 36 pt circle in a 44 pt touch area | `Features/Today/TodayView.swift` |
| Answer buttons | Logging a yes or no, or that something is done. Words, in the color of the mark they leave | `Features/Habits/HabitViews.swift`, `answerButton` |
| Primary button | The one main action: an `ink` capsule, 54 pt tall, at the bottom | `Features/Meals/MealEditor.swift`, `saveBar` |
| `DayStrip` | Choosing today or one of the seven days before it | `Shared/DayStrip.swift` |
| `SwipeRow` | A row with shortcuts. Each one also needs a button | `Shared/SwipeRow.swift` |
| Suggestion card | What the assistant advises now. The only dark card on a main page. It advises and never logs | `Features/Today/TodayView.swift`, `suggestionContent` |
| Assistant card | What the assistant saved or proposes in the chat. Edit on the left, main action on the right | `Features/Assistant/AssistantView.swift`, `cardView` |
| `settingsCard` | A group of settings in Account and in setup | `Features/Account/ProfileViews.swift` |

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
- Warn, don't forbid. Say what a choice costs and let the person decide.
- No emoji, no exclamation marks, no slogans.
- Format numbers, dates and times with `Fmt`, so every language gets its own.

## Widgets and the watch

- A widget is a smaller piece of the same system, with the same colors and marks. iOS can take the color away, so also tell states apart by shape. `Plate` handles the backgrounds.
- The watch shows one thing at a time on black, in the same colors. The main action is a wide capsule at the bottom. Check 40 mm and 46 mm.
- Anything the Digital Crown does also has buttons.

## The website

The website in `apps/web` uses the same colors, listed at the top of `app/globals.css`. Its page background is a little lighter than `ground`. Show the real app in pictures, with made-up numbers.

## Known gaps

These are open, and help is welcome. Open an issue first.

- **Larger text.** Sizes are fixed, so the text size set in iOS changes nothing in the app.
- **Dark mode.** There is one light theme.
- **Names in code.** Only colors have names. Sizes, corners and spacing are numbers in each view.
- **Contrast.** White on `good` is 3.3:1. Keep text on it at 17 heavy, with a check mark.
