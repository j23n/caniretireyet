# UI

What the app looks like and how it behaves, on iPhone and Mac. It's built with SwiftUI on iOS 26 and macOS 26, using the system's Liquid Glass look.

## Who uses it, and when

The app has one user, and three situations to design for:

| Situation | Where | How often | What matters |
| --- | --- | --- | --- |
| **Monthly check-in** | Mostly iPhone | Monthly, about 5 minutes | Speed. Import the month's files, look, save. It ends with this month's answer. |
| **Planning session** | Mostly Mac | A few times a year, 30–60 minutes | The plan as the chapters of a life, each with its money and its inputs in words, levers to try a change, comparing two plans. |
| **Looking after the data** | Mac | Occasionally | Adding and closing accounts, importing, fixing a value, looking at the files. |

Plus the glance: "how am I doing?" in a widget or on Today.

**Tone.** Money is emotional, so the app stays calm and matter-of-fact:

- no confetti, streaks or red alarm screens;
- uncertainty is shown honestly, e.g. "in 9 of 10 simulated futures", never as a single promised number;
- nothing ever scolds you;
- plain, complete sentences that say what a thing is or does. Headings and buttons name a thing or an action. No taglines or fragments ("Once a month, a short note."), no two phrases joined by a middle dot outside compact status lines, no setups with a twist ("X. Never Y."), no "the one thing", and no claims about being honest.

## Navigation

Each place answers one question, and each number has one home. Other places show it only to lead there.

| Place | Its question |
| --- | --- |
| Today | When can I stop, and what changed? |
| Budget | Where does my money go? |
| So far | Am I on track? |
| Ahead | What would change the date? |
| Accounts | What do I have? |

**iPhone:** a tab bar with these five tabs.

```
   ◉ Today    ◔ Budget    ◷ So far    ↗ Ahead    ▥ Accounts
```

- **Today** has a badge while a check-in is due or under way, and the check-in is in its card of what's to do ([Today](#today)).
- **Accounts** has the accounts, what you hold, the latest transactions, and *Add files*, *Month by month* and *Prices* ([Accounts](#accounts)). An account opened from elsewhere in the app opens there.
- **Settings** opens from a gear button in Today's toolbar. It's rarely needed, so it doesn't take a tab. *Sync* and *Files & backups* are in it: the library's banners (a sync conflict, a file that couldn't be read) open them there with *Review* or *Show details*, also from the check-in, which closes first and stays open. In an import they open it over the import, which is as you left it when you go back.
- **A check-in** is due within a few days of the month's end, or past it. Its month is that of the date it opens on: after missed months that's today, since one check-in covers them. The rest of the month, Accounts has the next check-in as a row, which starts one early.

**Mac and iPad:** a sidebar with a content area.

```
Today                          •     ← while a check-in is due or under way
Budget
So far
Check-in                             ← only while one is under way

Ahead                                ← the main plan
  Base case                 2051     ← the year of its last Monday
  Part-time from 50         2050
  Compare plans                      ← with two plans or more

Accounts                  97.330     ← the total of the open accounts
  ● Cash               ◷  12.990     ← a group: its color dot and subtotal;
  ● Investments           71.300        ◷ when one of its values is stale
  ● Crypto & gold         13.040
  ● Pension · Property · Debts
───────────────────────────────
✓ Synced on 3 devices          🗂    ← opens Sync; the folder, Files & backups
```

- **Ahead** opens the main plan, or "create your first plan" when there are none. Under it is every plan, with the year of its latest last Monday once there is one.
- **Check-in** is a row while one is under way or on screen. One that's due is in the card of what's to do, on Today and Accounts. *New Check-in* (⌘K) starts one at any time.
- **Accounts in the sidebar.** The sidebar shows the groups, not the accounts, so it stays short however many accounts there are.
  - *Accounts* opens the accounts' page and shows the total of the open accounts on the right: the groups' subtotals added up.
  - Under it, a row per group that has open accounts (Cash, Investments, Crypto & gold, Pension, Property, Debts), with its color dot, a small clock when one of its accounts' values is stale, and its subtotal on the right, on one line; a long name wraps. Subtotals and staleness are the same as in the list. Amounts are placeholders while they're hidden.
  - Selecting a group shows its accounts alone, open and closed. Selecting an account shows its detail over it. Opening an account from elsewhere in the app shows its detail over *Accounts*.
  - The sidebar follows the library, also when it changes on the other device: a group appears once it has an open account, and a selected group left without open accounts gives way to *Accounts*. An account's detail open over it stays.
- **Add files, Month by month and Prices** are pages over *Accounts*, from its page. ⌘⇧I and files dropped on the window open the import there too, with all of them.
- **The line at the bottom** says how sync is doing: "Synced on 3 devices", "Sync is off", or what it's doing, and "Sync needs you" when it has a question. It opens Sync, and the folder beside it *Files & backups*.
- **Settings** is the standard Settings window (⌘,).
- **Menu commands:**

  | Command | Shortcut |
  | --- | --- |
  | New Account | ⌘N |
  | New Check-in | ⌘K |
  | Paid in Cash… | ⌘⇧P |
  | Import… | ⌘⇧I |
  | Recalculate | ⌘R |
  | Hide Amounts | ⌘⇧H |
  | Duplicate Plan | ⌘D |
  | Export Calculations… | — |

- **Drag and drop:** dropping a CSV anywhere on the window starts an import.
- **Window size (Mac):** the window opens at 1200 × 800 and can be made as small as 900 × 600. Every page scrolls, with what's pinned to it (the import's column settings) scrolling too when there's no room, so no page makes the window taller than the screen.

### The menu bar item

On the Mac, your last Monday in the menu bar, always in sight. It's off until *Show your last Monday in the menu bar* is on in Settings, and dragging it out of the menu bar turns it off. A click opens a panel:

- "Your last Monday", the date on the dusk, as Today has it. It opens the plan.
- "Budget in November": what's left over, what was spent and the bar, as on Today. It opens Budget.
- *Import…*, *Sort 5 Transactions* while the latest month has some to sort, and *Open Last Monday*. Each brings the app's window to the front, or opens one.

Hidden amounts are hidden here too, and the date stays. It shows while the app runs, also without a window.

## Today

The home screen. It answers "When can I stop, and what changed?": your last Monday, then what's to do, the latest, and what each of the app's other places says now. One order at every width. On iPhone, top to bottom:

```
┌──────────────────────────────────────────┐
│ Today                              👁  ⚙︎ │
│ ╭──────────────────────────────────────╮ │
│ │ Your last Monday              (dusk) │ │
│ │ 27 March                             │ │
│ │ 2051                                 │ │
│ │ At 63 · in 9 of 10 futures           │ │
│ │ About 25 years from now.             │ │
│ │ (← 2 weeks sooner since September)   │ │
│ │ ~~~~~~~~~~~~~~~~~ ◓ ~~~~~~~~~~~~~~~~ │ │
│ ╰──────────────────────────────────────╯ │
│ THE LATEST                               │
│ ╭ 🗓️ What changed in September ───── › ╮ │
│ │ ▇▇                                   │ │
│ │ ▇▇  ▇▇                       ▇▇  ▇▇  │ │
│ │ ▇▇      ▇▇             ▇▇▇   ▇▇  ▇▇  │ │
│ │ ▇▇          ▇▇                   ▇▇  │ │
│ │ In  Tax  Spent  Saved  Markets  Total│ │
│ ╰──────────────────────────────────────╯ │
│ ╭ 🛋️ Next ────────╮  ╭ ✅ Next ────────╮ │
│ │ 10 years of     │  │ 31 Oct          │ │
│ │ spending        │  │ in 6 days,      │ │
│ │ ▇▇▇▇▇▇▇▇▇▇▇░░░  │  │ for October     │ │
│ ╰─────────────────╯  ╰─────────────────╯ │
│ AT A GLANCE                              │
│ ╭ Budget ──────────────────────────── › ╮ │
│ │ 271 € left over                      │ │
│ │ in September                         │ │
│ │ ◯ ◯ ◯ ◯ ◯ ◯ ◯                        │ │
│ ╰──────────────────────────────────────╯ │
│ ╭ So far ──────────────────────────── › ╮ │
│ ╭ Ahead ───────────────────────────── › ╮ │
│ ╭ Accounts ────────────────────────── › ╮ │
└──────────────────────────────────────────┘
```

Then, between the latest and *At a glance*, the offer of the yearly notes once there's an answer, and *Import your first values* before the first check-in. On a page of 640 pt or more (the larger iPhones in landscape, the iPad, the Mac) the answer is a banner across it, and the latest and the glances have two columns.

- **The answer.** The main plan's latest results, or else the answer recorded at the last check-in, in a card (`TodayHero`). A tap anywhere on it opens the plan. VoiceOver reads it as one, with "Opens the plan". When the plan stops at an age you picked, *Your pick* stands under it, with how sure that day is ([The plan](#the-plan)).
  - The card is the app icon's dusk (`DuskBackground`, shared with the widgets), its words in white over the horizon and the sun: "Your last Monday", then the date as the one big number, the day and month on one line ("27 March") and the year under it in the sun's light ("2051"), 64 pt heavy, growing with Dynamic Type and smaller only when it must: the Monday on or before the day the earliest age is reached, Glance's `LastMonday`. Under it how sure, "At 63 · in 9 of 10 futures" (`TodayText.ageAndFutures`), and how far away, "About 25 years from now." (`TodayText.away`, rounded to the nearest year from two years on, else in months; left out once it's passed). The horizon and the sun are a band of the same height at any size, so larger type never runs into them. On a short screen (iPhone in landscape) the date is on one line, smaller, over a lower horizon. No ⓘ: the plan explains the answer, and carries the disclaimer.
  - **The way there.** On a page of 640 pt or more the card is a banner across it, 276 pt high (`TodayWayCard`): the date and its year on one line, 50 pt, how sure and how it moved under them, and a horizon that climbs from *Now*, with your net worth, to the sun setting at *Your last Monday* and its year. Flags on the way are what your plan pays for or gets once ("New car, 2031"), then milestones ("$500,000, mid 2029"), each where its date falls between now and then. A flag only shows when it has room for its words (`WayFlag.flags`), the plan's own first. With the largest text sizes, without a date, or once the date has passed, the card is the one the iPhone has.
  - Without a date (you could retire today, or no age works out) the card asks "Can I retire yet?" and answers "Yes", with "You could stop working today, in 9 of 10 futures.", or "Not yet", with "No age works out in 9 of 10 futures yet. The plan shows what would change that."
  - **How it moved:** a chip under it, white on the dusk, with how the date moved since the check-in before the latest, against the Monday recorded there (Glance's `LastMondayMove`), in weeks, months or years: "2 weeks sooner since September" in blue, or in years of the earliest age when one of them has no Monday, "2 years later since September 2025" in orange, "The same as in September" in grey. Not shown without an answer recorded at an earlier check-in.
  - **Status:** while the main plan calculates (a check-in's run, or Today's own), "Updating 34%" with a bar under the chip; when it can't run, "Can't be calculated: …". The date stays meanwhile.
  - **Before there's an answer** the card is titled "Your last Monday" and has one next step. Without a main plan: "Make a plan to see when you could retire." with *Create a plan*, which creates "Base case" from the latest check-in, makes it the main plan and opens it, as Ahead's *Create your first plan* does (when there are plans but none is the main one: "Choose a main plan to see when you could retire." with *Open Plan*, where *Set as Main Plan* chooses it; when the main plan's file couldn't be read: "Your main plan's file couldn't be read, so it has no answer." with *Show Details*, which opens Sync). Why *Create a plan* failed shows under it until the plans change. With a main plan not yet calculated: "Calculate Base case to see when you could retire. Each check-in then records its answer." with *Calculate*; while it runs, "Working out Base case… 34%"; a plan that can't run says why, with *Try Again* and *Open Plan*.
- **Calculating on its own.** Today calculates the main plan when it has no results, or when they no longer fit the plan or your data (after a check-in, an import or new prices), so the date shown is the latest ([Calculating](#calculating)). A plan that couldn't run isn't tried again here: it waits for *Try Again*.
- **The latest** (`TodayLatest`). What's new since the last check-in; not shown before the first.
  - **🗓️ What changed in September**, titled by the days of the check-in ("What changed since 15 Aug" when they don't start at the end of a month): a bar for each step from what came in to what net worth gained, each from where the one before left off (`WhatChangedSteps`): *Came in* (a pension's contributions with it), *Tax*, *Spent*, *One-off*, *You saved*, then *Markets*, *New accounts*, *Lost value* and *Other*, and *Net worth*, the change. Only those that aren't zero, and at most eight: with more than seven, what's neither saved nor markets folds into *Other*. When the pay covers other days than the check-in, or there's none, the bars start at *You saved*. It opens [What changed](#what-changed).
  - **The next milestone**: the main plan's ([Milestones](#milestones)), with how far there and when it typically comes, or the ones passed at the latest check-in. It opens So far.
  - **✅ The next check-in**: its date and how soon ("in 6 days, for October", "tomorrow", "today", "ready to start"). It starts the check-in early. Once one is due or under way, it's in what's to do instead.
  - **A budget to try**, only where the page has two columns: "🍝 Eat out for 50 € less a month, 12 Mondays sooner", a third less for eating out, shopping or travel, whichever comes first with a budget, rounded down to 1, 2 or 5 and zeros (Planner's `PlanDocument.spendLess`). It opens Budget with the change being tried ([Trying a budget](#trying-a-budget)). Not shown when it wouldn't bring the date closer, or while another change is being tried.
- **At a glance** (`TodayGlance`). A card for each other place, with the one thing it says now; a tap opens it.
  - **Budget**: what the latest month has left over ("271 € left over", "in September. Bills went 42 € over."), and a ring for each category: how much of its budget is spent, or how full it is, and red all around when it went over. Without budgets, what was spent.
  - **So far**: where the year stands against January's plan ("3.456 € ahead", "of what you planned in January, with 31% of your pay saved") and the year's two lines, small.
  - **Ahead**: *Try a change* and three ideas the plan doesn't have yet, each with how far it moves the date ("Rent out a room ← 13 mo"). The days come from `IdeaStore`, which Ahead's own list uses too. They're worked out one after the other in the background once the plan's day is known, and show as they arrive. Once you've stopped, *Your life ahead*.
  - **Accounts**: net worth, how it changed in a year and how much of it your plan counts ("+36.210 € in a year, 141.455 € of it in your plan"), and what each group makes up, as a strip with its amounts.
- **Keep your goal in view.** Once there's an answer and *Make your date firmer* is gone, once, while any of the yearly notes is off: "Retiring is years away. A few times a year, a short note can show how far you've come. Never amounts, never about markets." with the yearly notes that are off ticked (of *Your year*, *Birthday*, *Records anniversary* and *Plan check-up*), *Turn On* and *Not Now*, and "Shown once. Settings › Notifications changes them later." *Turn On* asks for permission and turns on the ones ticked, leaving the others as they are. Either button puts the card away for good. See [Notifications](#notifications).
- **Make your date firmer** (`FirmerDateCard`). After first launch, under the answer and the latest: "It stands on a few rough numbers so far." and what makes it firmer, each done with a check mark, the next one's button highlighted. It goes once all but the home are done (it doesn't move the date, and not everyone has one), or with *Hide This*. On another device it shows while starting estimates are open.
  - *Bring in a bank statement*, first: "A CSV file from your bank replaces two guesses: what you earn and what you spend." *Choose File…* opens the import, which then says what the file says ([Import](#import-mac-first), "After an import").
  - *Bring in your broker's file*, once the bank's is in, while the investments or the pension are still rough.
  - *Spending once you stop*: "Often it isn't what you spend today." A slider that shows what it does to your last Monday before the plan has it. Not once you've stopped working.
  - *Home, mortgage and debts*: "They count in your net worth. The date stays." Rough amounts that become starting estimates.
  - *A note each month*: turns on the monthly note ([Notifications](#notifications)).
- **Import your first values.** Before the first check-in: "Your accounts get their values from the files you import: bank statements, broker exports or a spreadsheet. Your history starts with them." with *Import Files…*. A library without accounts shows "No accounts yet" in place of the page, with *Import Files…* and *Add an Account*.
- **What's to do.** A card under the answer, only when something needs you: the check-in first ("December check-in", "Due in 3 days, about 5 minutes", *Start* or *Continue*), then what needs attention: stale accounts (not one that holds nothing: see [Accounts](#accounts)), accounts with problems in their trades, prices and exchange rates that are missing, old or couldn't be fetched (each opens Prices, or the instrument, where they're fetched or typed in), sync conflicts that were merged, and plan warnings. Each is a compact row: what ("Fondo pensione"), why in a short line ("Last value in May"), and its action ("Update", "Fix", "Add Price", "Fill In"); the whole row opens it. The first three show, then *2 More*. *Update* on an account opens [Update](#update), which goes on with the other stale accounts. An account brought up to date today stays under the list with a green check, what it got ("No transactions, priced today") and *Undo*, or with a gray clock when it has no new value yet ("Still from September, asks next month"); with nothing left to do the card says "Everything is up to date", or "Nothing left to do" while one still waits. An account whose trades have problems (more sold than held, an opening without a cost, a statement that differs from the trades: the notes its page shows) gets one item that opens it: "Directa · 2 problems with trades: More sold than held · VWCE differs from the statement". Prices and exchange rates missing on past month ends get an item each, which opens *Fill In Past Prices*: "Past exchange rates for US$ are missing · US brokerage isn't fully counted in your net worth for Jun 2018 – Dec 2021".
- **Hidden amounts:** amounts hide as they do everywhere else (`AmountText`, `AmountSentenceText`): the bars, the rings, the lines and the strip keep their shape. The date, the ages and the futures have no amounts; in a feedback screenshot they hide.

### What changed

What the bars on Today open: the same bars, larger, with what was saved said as time, then your pay and what moved net worth, a tile each, from Tracker's `WhatMoved`, and links to *Month by month* and *Accounts*. Each tile has a line per part that isn't zero, with a dot in its color, its name and its amount, and a rule over the line that adds them up, which always shows, as do *Came in* and *Spent* on the pay and *You saved* on net worth.

- **💶 Your pay in September**, titled by the days the pay covers (or "… since 15 Aug" when they don't start at the end of the month before): the savings rate over the values dated since the check-in before (PROGRESS.md, [Money in and out](PROGRESS.md#money-in-and-out)). *Came in*, *Pension* (what was saved into pension funds and TFR), *Tax*, *Spent*, *One-off* (money from outside, such as an inheritance: saved, but neither came in nor spent), then *You saved*, which they add up to: what was saved over the days of the pay account ([PROGRESS.md](PROGRESS.md#money-in-and-out)), the one-off with it. They're the check-in's own days when that account has a value on the check-in before, and the two tiles' *You saved* are the same. After a check-in in the middle of that account's month or quarter, such as a car bought from a statement line, they start at its value before: "Your pay since 31 Dec", which counts the purchase and the money that paid for it, while *Your net worth* splits the change since the purchase. Beside them a ring of what came in, split into what the pay saved, spent and tax, with the savings rate in its middle, what the pay saved of the pay after tax ("39%", "saved"), which leaves a one-off out. Only when a cash or savings account in net worth records money in and out in the days. Tax is the tax recorded with those values and what moved into tax pots outside net worth over the pay's days, counted when it's paid, as the savings rate counts it.
- **🌤️ Your net worth in September**: *You saved* (worked out from balances and trades, with a tax bill counted when it's paid: money moved between your accounts cancels out, a one-off counts and what a new account already held doesn't), *Markets*, then *New accounts* (what accounts whose records start in the days held then, and the change in what an account that started just before them started with, once a value in the days covers its days too), *Lost value* (belongings' depreciation) and *Other* (what nothing explains), or one *Other* for all of them when there are more than two, and *Net worth*, the change. Beside them the same as steps: each bar from where the one before ended, net worth's from zero.
- While amounts are hidden, the ring and the steps keep their proportions; in a feedback screenshot they hide, and so do the titles.
- **Saving as time.** What was saved, said as time of the main plan's retirement spending a year (`SavingAsTime`, in Glance). This page and a check-in's ending say it with the amount and what markets did: "You saved 1.500 €, about 2½ weeks of expenses. Markets added about 7 more." (or "Markets took about a week."). Days below a week, then weeks, months and years, in halves below 3¾ and whole above, all "about". What markets added is counted in the saving's unit and said only when it rounds to at least a half of it; what they took is said in its own unit, from a day. Nothing without a main plan with spending, or when nothing was saved. An amount hides with the eye and the time stays, which doesn't give it away on its own; in a feedback screenshot the sentence hides as a whole.

## Budget

Where a month's money went, against the plan's budget ([PROGRESS.md](PROGRESS.md#the-budget-month)). Budget opens on the latest month with something to show. Until there's any spending, *Month* and *Year* say "No spending yet" and offer an import.

A budget belongs to a category, such as *Groceries*. What's inside it, such as *Supermarket*, only shows where the money went. The budgets are the plan's spending, so changing one moves your last Monday. Going over one is information: the page shows the amount, and doesn't block or scold.

**Month**, with arrows back to the first month with a record of an account in the budget:

- **What's left over**, large: "271 € left over", "42 € over" or "Right on budget". Beside it is what was spent, "of 4.333 €", with a bar that has a piece for each category in its color, and what was put aside.
- **Spending by category**, a row for each category with a budget: its emoji, its name, what was spent "of 520 €" and a bar. One that's over says "42 € over" and its bar shows it. Within a twentieth of the budget nothing is said. A category that [fills up](#a-category) shows what's saved up of what it's full at. *Everything else* has what no category's budget is for, and *Sort 5* while some transactions have no category. A row opens [the category](#a-category). *Edit* beside the title opens [the categories](#categories) in a sheet, to add, change or hide them.
- **What's missing** is said under them: a card whose statement hasn't come, an account whose balance changed and nothing says why, an amount that couldn't be converted, a one-off that isn't counted.
- **+** in the toolbar types something [paid in cash](#paid-in-cash).
- **Regular payments**: "8 a month, 1.418 €" ([below](#regular-payments)).
- **Give pay a job**: "Off. Say what your pay is for once it's in", or since when it's on ([below](#giving-pay-a-job)).
- **Your plan uses this budget**: "4.333 € a month until your last Monday, 13 February 2040. Change it and the date moves with it.", with *Change Budget*. On a wide page [the budgets to change](#change-budget) are beside the month instead.

A closed month is held against the budget it closed with. An earlier one without a budget of its own is held against today's.

**Year**: "2026 so far", with a bar for each month and the budget as a dashed line. A bar opens its month. The rows are a month's average. Under them is [where your money went](#where-your-money-went). Once a year has enough months, a card names the category that costs less than its budget, how much, and what counting on it would do to the date, in Mondays.

A plan with one total offers *Set Budgets* ([the first budget](#the-first-budget)). Without a plan the page shows the spending alone, and says that budgets belong to a plan.

**Retirement**, once there's a plan: [a month in retirement](#a-month-in-retirement).

### A month in retirement

"A month at 68", with a slider for the age, from when you stop to the plan's end: who pays (your money, pensions, other income) as a bar and a line each; what goes out, the largest category first; and what's left by then, typically and if markets go badly. A budget being tried counts here too, except in what's left, which is dimmed until it's kept.

### Where your money went

In Budget's *Year*, under the categories, when the year has money in and out recorded: where what came in went ([PROGRESS.md](PROGRESS.md#where-your-money-went)).

- **The period:** the year ("2026 so far"), its latest month ("October"), or, for this year, the last 12 months. One without money in and out recorded isn't offered.
- **The sentence:** "57.600 € came in. You saved 14.800 € of it, spent 33.000 € and paid 9.800 € in tax."
- **The chart**, left to right: on the Mac and iPad, who paid what came in, and what went into pensions; what came in; what was saved, spent and paid in tax; then what was saved by account group and what was spent by category, largest first, with *Not sorted*, the rest of what was spent. Who paid is named by the income lines, the three largest, then *Other income*; without such lines it's one part, *Into your accounts*. A bar per part, as tall as its amount, and ribbons between them in the color of where the money went. Each bar has its name and amount; on iPhone the last column has only a category's emoji or a group's icon and the amount, and tapping one names it under the chart. More than seven categories fold the smallest into *Other categories*. Groups show only when more than one saved and none took money out, and not with a one-off, which the groups count but nothing came in for.
- **Notes under it**, a line each when they apply: a one-off ("One-offs added 20.000 € to what you saved; they didn't come in as pay."), no lines sorted yet, lines sorted that add up to more than was spent, accounts that couldn't be converted. A flow that can't be drawn (more went out than came in) says so instead of the chart.
- **Hidden amounts and feedback.** Amounts hide; the charts' shapes stay. In a feedback screenshot the charts, who paid, the shops, the lines and the names of your own categories are hidden too.

### Spending categories

Categories belong to groups ([IMPORT.md](IMPORT.md#categories)), and these screens show the groups: *Spending by category*, a line's badge, the badges its editor offers and Settings › Categories. When a line has a category inside a group, its editor offers that one too, chosen.

A badge shows a group's emoji and name on its pastel color, with its own ink, as a tile's tint is (`CategoryTint`, `CategoryBadge`). A suggestion's badge is dashed with a question mark until the line is checked. A name longer than 16 characters is cut with "…" on badges and in *Spending by category*. The app's nine groups each have a color; one of your own gets one picked from its ID until you choose one.

### A category

What a row of Budget opens, in a sheet on iPhone and beside the month on a wide page.

- **A month**, with what's left or over, and a year's average against the year before's.
- **Its budget**, with *Change*, and **Keep what's left for later**: what a month doesn't spend stays for the next ones, "for a big trip or a yearly bill". *Full at* says how much is enough, or *No limit*. The page then says what's saved up, from when it counts, and when it's full. What a month spends from it doesn't count against that month ([PROGRESS.md](PROGRESS.md#filling-up)).
- **How much longer you work for it**: "You work 14 months longer to pay for it." Each category's is worked out after the plan's date, one after the other.
- **Month by month**: the year's bars with the budget as a dashed line. A bar's part over the budget that month had is red. *Everything else* is held against today's budget, because its categories are the ones without a budget now. One that fills up shows what's saved up and what each month spent, and says how the largest month was paid.
- **What's inside it**, such as *Supermarket* and *Bakery*, with what was spent on each.
- **Its transactions**, newest first. One opens [its editor](#a-months-lines), which can change its category, split it, or say that it wasn't spending.
- **Edit** opens the category's own page: its name, its emoji, its color, whether it's offered when sorting, and what's inside it, with *Add Category…* for another one. *Everything else* has none, since it isn't a category.

### Change Budget

An amount a month for each category and for *Everything else*, with − and + beside a field to type in. A step is 10 a month, and 20 above 600. Under the name is what you usually spend. A cost that starts or ends, such as a mortgage, is a line under its category; it's on top of the budget and changes in the plan.

- **Your last Monday** is at the top and follows each change.
- **Together** adds the budgets up, "4.283 €, 50 € less than now".
- **After you stop, too** makes the spending once you've stopped follow, by the same amounts. It starts on while the two are the same, and stays as you set it while the page is open.
- **Try It** closes the sheet and leaves the change on trial. *Cancel* forgets it.

A change counts from this month on. Once you've stopped working, the budgets are the spending in retirement.

### Trying a budget

A changed budget is tried first: Budget shows it against the month, and the bar over the page says what it does to your last Monday, "12 Mondays sooner", with *Undo* and *Keep* ([Undo and Keep](#undo-and-keep)). It adds up with what's tried on Ahead.

This is the one place that counts in Mondays. Everywhere else a change is said as a date, or as "9 months later".

### The first budget

*Set Budgets*, for a plan with one total: each category starts with what you usually spend on it, rounded, once three months or more say so. Change what you like. The page says what they come to against the plan's total, and what that does to your last Monday. *Use This Budget* puts them into the plan. The spending after you stop stays the same, divided the same way.

### Sorting

What *Sort 5* opens: the spending without a category in the months shown, one transaction at a time ([IMPORT.md](IMPORT.md#categories)). "1 of 16" is in the bar. After an import that brought some, its last page offers it too.

- **On top** who it's from, the amount, the day and the account.
- **Category**: the suggestion is chosen already, with what it goes by, "3 of 4 from SUMUP went here". Any other is a tap away, and *New…* adds one.
- **The same for the 3 others from Luca**, and **Remember it for the next import**, two switches. They start on, but off when another with the same words isn't spending, such as money moved to someone you also paid.
- *Save and Next*, *Skip*, *Split…* and *It wasn't spending…*, which opens the transaction's editor.
- **Undo** takes the last one back, with the others it changed and what it remembered.
- **At the end** "All sorted", or "2 skipped" with *Sort Them Now*. The skipped ones count under *Everything else*.

What no transaction says, such as a typed total, can't be sorted here.

### Splitting a transaction

For a shop that sells more than one thing. The bank's amount stays; only what it was for is divided.

- **The first part** is typed, or moved with the slider in round steps. The rest is the second part's.
- **What each is for** is any category, or one inside it.
- *Split It* saves it. *Don't Split It* puts all of it in the larger part's category. A file can have a line with more than two parts; the page says that all but the first go to the second part.
- In a list it's one line, "Shopping and Toys". A list for one category has only its part, "Toys, part of it".

### Giving pay a job

For someone who gives every dollar a job as it comes in, and doesn't plan a month ahead. It's off until it's turned on, and runs on imported statements: a new income line is new pay, with nothing else to enter ([PROGRESS.md](PROGRESS.md#giving-pay-a-job)).

- **Turning it on.** The row *Give pay a job* on Budget opens *Give Pay a Job*: what it is, and where you start. What's in the accounts on budget is split into the latest pay, what the categories have left, what's saved up, and **Cushion**, which is the rest. *Start with November's Pay* goes on to that pay. Later the same page says since when it's on, with *Turn Off…*, which forgets every job and changes nothing else.
- **Give It a Job.** "Still without a job 638 €" over a bar of the pay, "6.100 € came in, 15 Nov and 30 Nov". *Back to its budget* has each category, filled in with what it used and what it went over: "39 € left", "42 € over". *Kept* has what saves up, tax and accounts that get money every month ("As every month"), the plan's next two one-off costs ("32.000 € in 2031") and the cushion. Each has − and + around an amount to type. *The last 638 €* puts all of the rest in one place. Money may stay without a job, and more can be given than came in: the page says so and doesn't block. Nothing is saved until *Done*.
- **Your last Monday** is under it. It stays where it is while spending gets no more than its budget. Beyond that it says how many Mondays later, as for a one-off cost.
- **Budget's latest month** then shows what there is now: what's in the accounts and as of when, *Left to spend* with "214 € of 617 €" for each category, and *Kept*. Pay that has no job is a card with *Give It a Job*. Earlier months, *Year* and *Retirement* are as before.
- **Over.** A category that's over has *Cover*: from another category that has enough, from what's kept, from the cushion, or the pay: while some has no job, *Give It a Job* fills it up, else it stays over until the next pay. Something kept opens where to move it, with what's over filled in, or no amount yet.
- **On a wide page** *Give It a Job* is beside the month while pay waits, in the place of the budgets to change.
- **New pay is offered a job** on Budget, on Today's *What's to do* ("November's pay is in", *Start*) and on an import's last page. A quarter of the pay or more has to be without a job, so a little left on purpose isn't asked about again.

### Regular payments

What's paid at a steady interval, found in the bank's transactions ([PROGRESS.md](PROGRESS.md#regular-payments)). *Every month* and *Once a year*, each with its total and the largest first. A row says who it's paid to, its category and what changed: "4 € more since September", or "on average" for a bill that is another amount each time. One opens its latest transaction. While amounts are hidden, they're in order of their names.

## So far

How you've been doing, from your own records, always against the main plan (or the first plan, when none is the main one), one year at a time. It answers "Am I on track?" on one page: the year against January's plan, three tiles, how much of your pay you kept, the year month by month, and the milestones on the way to your last Monday. See [PROGRESS.md](PROGRESS.md). The plan appears only as what you're measured against and as a dashed line ("your plan's 28%"), never as what's measured, so editing the plan doesn't change the past, only the lines it's set against. Money in and out is the library's, the same under every plan. Where the money went is on Budget ([below its year](#where-your-money-went)).

- **Where it opens.** At the top, on this year. Today's tiles open it there, the import's *Open So Far* opens it too, the *Your year* note opens it on last year, and Ahead's "21.572 € ahead ›" opens it. A year in [*In and out*](#in-and-out) opens that year at the top.
- **Nothing to show yet:** without a check-in, "So far starts with your first values. Import a file to add them."; without a plan, "So far follows your main plan. Create one on Ahead."

```
┌──────────────────────────────────────────┐
│ So far                                   │
│ ╭──────────────────────────────────────╮ │
│ │ (‹)        2026 so far               │ │
│ │     3.456 € ahead of January's plan  │ │
│ │                      ▅▆▇●           │ │
│ │ ▁▂▃▄▅▆▇▇┅┅┅┅┅┅┅┅┅┅┅┅┅┅┅┅┅┅┅┅┅┅┅┅┅ │ │
│ │ J F M A M J J A S O N D              │ │
│ ╰──────────────────────────────────────╯ │
│ ╭ 💰 You saved ───╮╭ 📈 Markets added ─╮ │
│ │ 34.221 €        ││ 33.684 €          │ │
│ │ 51% of your pay ││ 10,8% in the year │ │
│ ╰─────────────────╯╰───────────────────╯ │
│ ╭ 🧭 Your last Monday, since January ──╮ │
│ │ 5 months sooner                      │ │
│ │ 16 July 2040 then, 13 February 2040 …│ │
│ ╰──────────────────────────────────────╯ │
│ ╭ In and out           [Months│Years] ─╮ │
│ │ ■ Saved  ■ Spent  ┄ Your plan's 28%  │ │
│ │ 54% 56% 34% 58% 56% …  38%           │ │
│ │ ▒▒  ▒▒  ▒▒  ▒▒  ▒▒     ▒▒  ┆┆        │ │
│ │ ██  ██  ▒▒  ██  ██     ██  ┆┆        │ │
│ │ J   F   M   A   M  …   N   D         │ │
│ ╰──────────────────────────────────────╯ │
│ ╭ Month by month          All figures ─╮ │
│ │ Nov  3 months sooner        +6.562 € │ │
│ │      13 February 2040                │ │
│ │ Oct  2 weeks sooner        +19.500 € │ │
│ │      7 May 2040 · markets rose 5%    │ │
│ │ (Show All 11)                        │ │
│ ╰──────────────────────────────────────╯ │
│ ╭ Milestones           What they mean ─╮ │
│ │ (🛋️)━━━(🧩)━━━●┄┄┄┄(💰)┄┄┄┄(🌅)     │ │
│ │ Aug     Oct    Now   early 2027      │ │
│ ╰──────────────────────────────────────╯ │
└──────────────────────────────────────────┘
```

### The year

Each year is measured against **your January plan**: the plan as it was at the year's first check-in, which the check-in keeps as the year's automatic baseline ([PROGRESS.md](PROGRESS.md#actual-vs-a-baseline)). It's named for the month it was kept in: "your October plan" when the year's first check-in came in October. A year without one is measured against a past baseline the library holds that starts before the year ends: "your 2021 plan".

The years run from your first record of an account the plan counts (a value, or a trade) through the latest check-in. The page opens at this one.
- **The year's card.** Its title ("2026 so far", "2025") and where it stands, each on one line: "3.456 € ahead of January's plan" in green, "1.200 € behind the 2021 plan" in orange, or in plain ink while it's still among the middle half of that plan's futures, "Right on January's plan", and "Ended 3.456 € ahead of …" for a past year ([PROGRESS.md](PROGRESS.md#actual-vs-a-baseline)); a long one shrinks to fit and keeps the line's height, so the card is as tall for every year. A year with no plan kept says why. On iPhone ‹ › step through the years, each shown only when there's a year there; on the Mac and iPad the years are side by side at the card's right, or with more than four ‹ › with *Today* (⌘[ and ⌘]). Then the year's chart across the card:
  - your money through it, an ink line from January: solid into each check-in, with a small dot there, lighter where it's valued from what you held and its prices, dotted where a price or a rate is missing (those holdings count as zero), with a larger blue dot at the last. A year without a check-in is valued from what you held and its prices, and the line runs through each check-in the check-in list shows and the end of every month without one (a value of another account alone, such as a pension fund's, adds no day), so what only a check-in can tell, like a bank balance, shows as a step at the next one. The line is the money in the plan as it was, in the base currency, as the milestones and the year's change count it;
  - what you planned in January: its median, dashed in blue, from its start to the year's end, labelled "planned in January" on the side away from your line. It's in the same money: its median in the base currency on each day (from money of its start where an inflation index allows), with the accounts it doesn't compare (an account added since with an older history, one its plan leaves out) at their value. Between the two, a blue wash where you're ahead and orange where behind. Before a plan kept later in the year nothing is washed. This year's line ends at the latest check-in, and what was planned runs on to December;
  - the gridlines' amounts at the card's edge where nothing is drawn, with the decimals they need to read apart ("1,1M €", "1,15M €"; placeholders while amounts are hidden), on a scale fitted to the year's money and what was planned, not from zero;
  - the months' initials along its bottom.
  - **Reading the line.** The pointer over the chart (the Mac, an iPad with a pointer), or a finger touched and held on it (a light tap of haptics), then dragged, reads the line at the nearest check-in or month end: a rule, a dot and a callout that reads as the History chart's does over its history: the date and where the value comes from ("31 Mar 2026 · check-in", "30 Apr 2026 · from prices"), the money as the headline ("312.480 €"), "Not every price is known" when a price or a rate was missing, what was planned and the gap as rows, all in short amounts, then a milestone reached there ("Passed 300.000 €."), and what changed that day ("55, a year sooner."). It stays inside the card. Amounts hide with the eye.
  - **VoiceOver** reads the card as its year and where it stands, and the chart as a chart: its audio graph and chart details give your money at each point and what was planned.
- **Tiles** under the card ([Tiles](#tiles)), the year's alone, in one row where there's room, else the last under the first two:
  - **💰 You saved** (mint: "34.221 €", "51% of your pay"; *You took out* below zero). The year's `PlanProgressYear.youSaved`: what the year's pay saved and its one-offs when money in and out was recorded in it, else what the money in the plan saved. When money in and out start later in the year, "48% of your pay since 1 Jul", and with one-offs, which aren't pay, "31% of your pay, and one-offs". Without a savings rate it says what was planned: "planned 13.463 € by now".
  - **📈 Markets added** (sky: "33.684 €", "10,8% in the year", of the money the year started with; "📉 Markets took", peach, below zero). A first year, which started later, says what kind of year it was for markets.
  - **🧭 Your last Monday, since January** (lilac): "5 months sooner", "16 July 2040 then, 13 February 2040 now"; *in 2025* for a past year; "The same" with the date when it didn't move. *Now* is the date Today shows, so a plan changed since the check-in counts; the dates before are the ones recorded at the check-ins. A first answer has only its date.

### In and out

How much of what came in after tax you kept: a bar for each month of the year, or for each year (*Months*, *Years*), as tall as every other, with what was spent in light orange over what was saved in blue, and the savings rate over it. A dashed line is the plan's own savings rate while working ("Your plan's 28%"): a year's saving as the crossover counts it, over the take-home pay of the work phase in force; left out without one.

- **A bar's kinds.** Months still to come are dashed outlines, months with nothing recorded are faint, and the one not over yet is lighter. Below zero (more was spent than came in) the bar is all spent and its rate is orange. A month has no rate, "–" and a faint bar, when nothing came in, less than nothing came in, or more tax than came in.
- **Reading it.** The pointer, or a finger touched and held then dragged, reads a bar as the History chart's callout does: "Came in 5.240 €", "Pension 520 €", "Tax −4.310 €", "Spent −3.000 €", "One-offs 20.000 €" when there are some, what they add up to, "You saved −1.550 €", and the savings rate, or why there's none. The rate leaves one-offs out. A value is counted in the month of its date, so after a skipped check-in its month holds two months' money, and the callout says so ("31 Oct · covers Sep – Oct"). Rates stay with the eye; amounts hide.
- **Years.** Every year with money in and out recorded, once there are two. A tap on one with a check-in opens it at the top of the page.
- **Not enough data.** When the year reaches back before the first record: "Money in and out is recorded since 30 Jun 2026: 3 months so far." A year without any says "No money in and out was recorded in 2024." Before anything is recorded, a card says how it gets recorded, with *Open Accounts*.
- **Off while a typed value lacks what moved.** While an open savings or investment account in net worth has a typed value after its first that lacks what moved ([ACCOUNTS.md](ACCOUNTS.md#typed-values)), one card, **Money in and out is off**, is in its place, *You saved* leaves out its rate, and Budget leaves out *Where your money went*: "Your savings rate and your money in and out are built on what came in, what went out and what you added. Some values typed for these accounts don't say what moved since the one before, so they're off.", those accounts by name, each opening its page, and "To turn it on, open each account and tap its typed values to add what moved, or set its Values to From imported files and import its statements."
- **VoiceOver** reads the chart as a chart, its rates as an audio graph; its summary names the months below zero ("In Jul 2026 more was spent than came in.") and those without a rate, each with why ("No rate in Aug 2026 (nothing came in)."). Each year has an action that opens it.

### Month by month

A row for each check-in of the year, newest first, the latest four until *Show All*; beside *In and out* on a wide page.

- **The row** says how the check-in moved your last Monday ("3 months sooner", "2 weeks later") with the date under it, and how the money in the plan changed since the check-in before. "A quiet month" is one where the date and all else stayed; "The same date" one where something else happened. "No date works out", "You could stop today" and "Your first date" say so. A check-in the plan wasn't calculated for is "Checked in".
- **What else happened** follows the date: "plan changed", "calculations updated", "saved more than usual", "markets rose 5%" when they moved a lot.
- ***All figures*** opens the year's check-ins as a table in a sheet (*Month*, *Money*, *You saved*, *Markets*, *Age*, *Moved*).
- **Under it**, a year whose check-ins stop early says so ("No check-ins after June: what you held is valued at its prices."), and one with missing prices or rates that those holdings count as zero and the line is dotted there, with *Fill In Past Prices…*.
- The months, the dates and the shares are hidden in feedback screenshots; amounts hide with the eye.

### Milestones

The points you pass on the way ([PROGRESS.md](PROGRESS.md#milestones)): round amounts of the money in your plan from 10.000 €, years of the spending you plan for retirement, shares of what retiring today needs, and the crossover, where a typical year's growth adds as much as you save. They're there to notice progress between the rare moves of the answer: a flag, a sentence, a row in a list, and on Today a tile with a little color, an emoji for each kind, and pink with 🎉 when one is passed. No badges or streaks, and nothing is taken away when markets fall back.

```
┌──────────────────────────────────────────┐
│ Milestones                          Done │
│ ╭ 🛋️ Almost there    typically early… ─╮ │
│ │ 10 years of spending             98% │ │
│ │ ▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇░  │ │
│ │ Last: 💰 300.000 €, Jun…  Then: ⚖️ … │ │
│ ╰──────────────────────────────────────╯ │
│ ╭ ⛵ Saving nothing more ──────────────╮ │
│ │ 71                                   │ │
│ │ If you stopped saving today, you     │ │
│ │ could still retire at 71; the coast  │ │
│ │ point is 67, when your first pension │ │
│ │ starts.                              │ │
│ ╰──────────────────────────────────────╯ │
│ What they mean                           │
│ ╭ 💰 Round amounts ────────────────────╮ │
│ │ The money in your plan passing       │ │
│ │ 10.000 €, 15.000 €, 20.000 €,        │ │
│ │ 25.000 € and on, each about a        │ │
│ │ quarter above the last: simple marks │ │
│ │ of the money growing.                │ │
│ │ ⚑ 300.000 €                Jun 2026 │ │
│ │ ⚐ 400.000 €       typically early 2… │ │
│ ╰──────────────────────────────────────╯ │
│ ╭ 🛋️ Years of spending ───────────────╮ │
│ │ …                                    │ │
│ ╰──────────────────────────────────────╯ │
│   (🧩 What retiring today needs,         │
│    ⚖️ The crossover, ⛵ The coast point)  │
│ ╭ Reached ─────────────────────────────╮ │
│ │ 💰 300.000 €               Jun 2026 │ │
│ │ 🧩 A third of what retir…  Jun 2026 │ │
│ │ 💰 250.000 €               Aug 2025 │ │
│ ╰──────────────────────────────────────╯ │
│ ╭ Ahead, typically ────────────────────╮ │
│ │ 🛋️ 10 years of spending  early 2027 │ │
│ │ ⚖️ The crossover            mid 2027 │ │
│ │ 💰 400.000 €              early 2028 │ │
│ ╰──────────────────────────────────────╯ │
└──────────────────────────────────────────┘
```

- **So far.** The way on a line ([So far](#so-far)): the ones reached, each with its kind's emoji in a ring and when; *Now* with the money in the plan; then those ahead and *Last Monday*, 🌅 with your age then, along a dashed line. The next one says how far there ("95% there"). A wide page shows eight, up to three of them reached; on iPhone they all scroll sideways, and it opens on *Now*. Whatever year is on the page, the line is today's. *What they mean* opens a sheet of wide tiles: the next milestone and saving nothing more; *What they mean*, a tile for each kind of milestone the plan has, explained, with the latest of it reached and the next ahead (below); then cards of what's been reached, newest first, and what's ahead, soonest first, each row with its kind's emoji (five of each, *Show All* for the rest).
- **Today.** The *Next milestone* tile ([Tiles](#tiles)), which opens So far; the milestones' sheet on So far shows the same tile, wide. Tinted by the milestone's kind, with its emoji: round amounts butter 💰, years of spending mint 🛋️, shares of what retiring today needs lilac 🧩 (🏖️ for all of it), the crossover peach ⚖️, the coast point sky ⛵. It shows the next milestone's name, its bar and how far there ("80% there"), and when the median future typically reaches it ("mid 2027"); "Almost there" from 95%. The wide tile adds the last one passed and the one after ("Last: 💰 300.000 €, Sep 2026", "Then: 💰 500.000 €"), and when markets took it back since the check-in before, a fainter bar where it was and "81% in August" in place of the last one. Milestones passed at the latest check-in (or at a month end since the check-in before) turn it pink until the next check-in: "🎉 Passed in September" and the name ("2 passed in September" and both), the coast point as its age, then "Next: 💰 400.000 €". Without a next one: "No more before the plan's end."; before the plan has results, it says the milestones show once it's calculated.
- **Plan.** In the chosen chapter, *Along the way, typically*: the milestones the median future reaches in it, each with its flag and when ("400.000 €", "mid 2027").
- **Check-in.** After saving, the *Next milestone* tile, as on Today: pink for the milestones passed since the check-in before, at this one or at a month end between them. A past check-in shows the next one on a card of its own ("⚑ Next: 5 years of spending, 80% there."). The shares of what retiring today needs and the coast point come with the month's answer, and show on So far.
- **The coast age.** On Today, once a calculation or a check-in has worked it out ([PLANNER.md](PLANNER.md#ages-without)): a small tile, ⛵ *Saving nothing more*, the age large and the coast point under it ("The coast point is 67."), sky, and mint once it's at or under the coast point ("Past the coast point, 67."). The sheet's wide tile says it in full ("If you stopped saving today, you could still retire at 63; the coast point is 67, when your first pension starts."), and so do the plan's key numbers. The coast point is a milestone: the first check-in whose recorded coast age is at or under the age the first pension starts, the first check-in that recorded one included ("Passed the coast point: saving nothing more, you could still retire at 67."). It stays under *Reached* when the age rises again.
- **The widget.** *Next milestone* shows the next one, its bar and when it typically comes ([Widgets](#widgets)).
- **What they mean.** In So far's sheet, between saving nothing more and the lists, a wide tile for each kind the plan has, in this order, in the kind's tint with its emoji: its name, what it means and why it matters, then the latest of it reached (a filled flag, "None yet." without one) and the next of it ahead (an outlined flag; "No more before the plan's end." without one, nothing without results). Round amounts are always there: "The money in your plan passing 10.000 €, 15.000 €, 20.000 €, 25.000 € and on, each about a quarter above the last: simple marks of the money growing." (its amounts placeholders while amounts are hidden). Years of spending need the plan's retirement spending: "What you have, counted in years of the 36.000 € a year you plan to spend in retirement." What retiring today needs: "The money in your plan against what retiring today would need. All of it means you could stop now." The crossover needs saving and growth: "From about 380.000 €, a typical year's growth adds as much as you save: from there, markets do more than your saving." The coast point needs a pension, and has nothing ahead: "When you could stop saving and still retire when your first pension starts, at 67." A kind with none on the ladder and none reached is left out.
- **Words.** A round amount is its amount (a placeholder while amounts are hidden; "A round amount" on the lock screen); "10 years of spending" ("Enough for 10 years of the spending you plan for retirement."); "Half of what retiring today needs" ("Halfway to what retiring today needs."), and all of it "All that retiring today needs: you could stop."; "The crossover" ("A typical year now adds more than you save."). Dates ahead are a part of a year, "early", "mid" or "late 2028", since they're the median of many futures.

## Check-in

Once a month: see where the month would leave you, replace what's estimated with real numbers, save. It opens as if the month went as usual: your last Monday, the budget and net worth are there from the start, and every account without a number yet has an estimate. Bringing in a file, typing over an estimate or confirming it takes its place, and everything above moves with it. **A check-in is saved only once every number in it is real:** *Save* waits until no estimate is left. It opens as a full-screen sheet on iPhone and as the Check-in page on the Mac and iPad, one scrolling page. On iPhone it takes over until it's saved or closed: a widget or a link opens nothing while it's open. Once it's saved, the saved page's tiles, a widget or a link close it, then open their place.

```
┌──────────────────────────────────────────┐
│ Close     October check-in         (Save)│  ← off while anything is estimated
│           31 Oct 2026 ▾                  │
│ ╭──────────────────────────────────────╮ │
│ │ If October went as usual             │ │
│ │ 28 March                             │ │  ← your last Monday, on the dusk
│ │ 2050                                 │ │
│ │ At 62 · in 9 of 10 futures           │ │
│ ╰──────────────────────────────────────╯ │
│ October as usual                         │
│ │ 93 € left over                        ││
│ │ You spent 2.140 € of 2.233 €.         ││
│ [ Add October's Files… ]                 │
│ ✓ Prices updated                         │
│ 2 of 5 accounts are still estimated      │
│ │ Conto Fineco                  4.900 € ││  ← dashed outline
│ │ You usually spend about 2.140 €       ││
│ │ Directa                      ✓ 61.204 ││
│ Net worth, estimated  424.261 € ▲ +2.060 │  ← pinned to the bottom; on the Mac
└──────────────────────────────────────────┘    what moved it under it
```

- **Date.** Defaults to today. In the first days of a month it suggests the end of the previous month (`CheckInDates.suggested(today:lastCheckIn:)`). The title says the month, with the date under it ("October check-in", "31 Oct 2026 ▾"). Tapping the date opens its menu (`CheckInDateMenu`): the suggested date ("End of October, suggested"), today when it's another ("Today: lines after today come next time"), and the latest three saved check-ins, each to edit ("September check-in, saved: edit it"), or to fix when one of its money accounts' months is off ("August check-in, saved: off by 35,05 €"). A calendar under them picks any other day: "Any other day adds a check-in between two you have: your lines stay where they are, and balances are compared there too." Tapping a date picks it; *Done* takes the calendar's, and *Cancel* or closing the panel any other way keeps the date it had. A check-in that isn't a new one says so in a banner: *Editing September's check-in* ("Open any account to change its lines, totals, trades or value. The month after opens at this one's closing balances, so a change here shows up there too: its check says whether it still adds up."), or *A check-in between two you have*, with the two dates, or *A check-in before your first*, with the first's date; each adds that the answer is only recorded at the latest check-in. See [Adding history](#adding-history).

  On iPhone the menu lists four dates, the one picked always among them, and *Another Date…* opens the calendar. The banner is one sentence: "Editing September's check-in. October opens at its balances, so changes carry forward."
- **Your last Monday** is the first thing on the page: "If October went as usual", then "If you save October now" once every number is in, the date and "At 62 · in 9 of 10 futures". It's worked out from the check-in as it is (`Planner.stopDay(of:library:near:options:)`), a moment after each change, and is dimmed meanwhile. Nothing is recorded until *Save*. A past check-in, or a library without a main plan and a birth date, has none.
- **The month** is under it (`CheckInSoFar`, `BudgetStore.filling(of:through:plan:counting:)`): "October as usual" while it counts estimates, what's left of the budget ("93 € left over", "You spent 2.140 € of 2.233 €."), and *Came in*, *Tax*, *Spent*, *One-offs* when there are some, *Saved* and the savings rate, as the savings rate counts them from the check-in before ([PROGRESS.md](PROGRESS.md#money-in-and-out)). An account whose value covers more months than the check-in, such as a pension's quarterly statement, counts all of them on its date, and the card says so: "Counts 3 months of Fondo pensione: 450 €." (`Valuator.longerSavings(after:through:)`). On the Mac and iPad, where it's beside the accounts, *Things that lost value* ("Not spent and not saved: it lowers net worth only.") and *Where the saved money went* follow.
- ***Add October's Files…*** opens the import ([Import](#import-mac-first)) in a sheet for the check-in's date: bank statements are read through that date ([IMPORT.md](IMPORT.md#bank-statements)), and broker exports, pension spreadsheets and any other file import as they do anywhere. Each import is written when you tap *Import*, with its own backup, and undone from its Done step or with `retire import --undo`. Import as many files as the month has; the page follows each one.
- **Prices.** Fetched for the date as soon as the check-in opens, and again after each import, for what the accounts hold then (Settings can turn this off). A line under *Add October's Files…* says their status in a few words ("Prices updated", "Check prices") and opens the price list, read-only: each price, rate and inflation value with its source and time, or why it couldn't be fetched. A price that couldn't be fetched uses the latest one known. An instrument without a price source gets its price on *Prices*.
- **Net worth**, "Net worth, estimated" while it counts estimates, on the date with the fetched prices, and its change since the previous check-in, in a bar pinned to the bottom, on the Mac and iPad with what moved it under it: "saved +984 € · markets +1.307 € · lost value −230 €". The parts add up to the change: they split it as Saved counts it (`Valuator.savedSplit(of:)`), so a one-off counts as saved and what nothing explains with markets.
- **The accounts** are one list, by what each needs (Tracker's `Valuator.checkInGroups(on:in:)`, `CheckInGroups`), under how many are left ("2 of 5 accounts are still estimated", then "Every number is in"). Each row has what the account is worth and a line on where that stands ("Adds up · 16 lines", "Typed, 31 Oct", "Your last value, from 30 Jun"). An account that holds nothing isn't listed. While some are estimated: "Save waits until each has its real number: from its file, typed, or confirmed."
- **Estimates** (Tracker's `Valuator.checkInEstimates(_:in:)`, `AccountEstimate`) are in a dashed outline, with what they stand on:
  - A current or savings account: its last value and the middle of its last months, amount by amount ("You usually spend about 2.140 €"). One whose lines are in but whose balance isn't: the balance its lines lead to ("From 38 lines, without the bank's balance").
  - An account that records trades: what it holds at its latest prices, with the money your other accounts' lines moved to it, or a usual month's ("Its latest prices and 500 € paid in").
  - A pension or an investment recorded as a balance: its last value and what's usually paid in. A loan: its last value and the usual payment.
  - A home and belongings have none: they keep their last value, or what they lose a year ("Loses 15% a year · was 18.630,00 €"), and never hold *Save* up. The row opens *Type a Value*, for a new one. Nor do an account that holds nothing, transactions without a category, or a month that's off by a little, which the row says.
  - An account brought up to date since the last check-in ([Update](#update)) has its month in parts. It's done when every part is; until then its row is the first part that isn't, "Through 18 Dec · Off by 35,05 €", and opens it.
  - A saved check-in, or one before a later one, has none: it keeps what it has.
- **An estimate's sheet** (`CheckInNumberSheet`) says what it stands on, with the amounts it's made of in fields: what the account is worth, and *Came in*, *Spent* and *Tax*, or *Interest*, or *Paid in*. *That's Right* confirms it as it is, and *Save* after a change. Spending follows a current account's balance until it's typed itself: 100 € less than estimated was most likely spent. What the amounts leave is *Moved between your accounts*. *Add Its File…*, or *Add Its Trades…* for an account that records trades, replaces the estimate too. What's confirmed is written as the account's value on the date (`Library.record(_:)`), in one edit with a backup labeled `check-in-number`; an account that records trades gets a deposit. A [starting estimate](#design-system) becomes an account of your own with its first real number.
- **Transactions to sort** show in a row under the accounts ("12 transactions to look at") with *Sort* ([Budget](#budget)).
- **Save** writes the fetched prices, FX rates and inflation values (a price you set by hand for the date stays) and records this month's answer. ***Close*** drops the fetched prices; what the imports wrote and what you confirmed stays, and the check-in goes on from there next time: the device keeps only its date (`AppPreferences.unfinishedCheckIn`). Until it's saved, no answer is recorded for it, on another device neither: there it opens with the estimates it still needs.
- **After saving.** The confirmation shows as soon as the prices are written, titled "October saved", with "31 Oct 2026 · all 8 accounts done · change it later from the check-in's date menu" under it, and *Done* pinned to the bottom. It's the same page as [Today](#today): your date as the hero, then *The latest* without the next check-in and the budget to try (a milestone passed since the check-in before turns its tile pink, [Milestones](#milestones)), and on the Mac and iPad the check-in's own tiles, *Lost value* (gray, when something lost value) and *Where the 1.060 € you saved went* (wide: what each account saved, at most six). The main plan then runs to record this month's answer (only for the latest check-in: see [Adding history](#adding-history)), and until then a card *Your last Monday* takes the hero's place with its progress ([Calculating](#calculating)), the same as on Ahead, without a Cancel button, and "You can close this now: the answer is recorded when it's ready." Then the hero is Today's answer card ([Today](#today)): your date on the dusk, the age and how sure ("At 62 · in 9 of 10 futures"), and the chip with how the date moved since the check-in before ("2 weeks sooner since September"); tapping it opens the plan. The hero and the tiles open what they open on Today, closing the check-in first. Without a main plan: "Create a plan to see your last Monday. Every check-in will then end with it, moved." with *Create a plan*. When there's no answer for the month, the last one ("Last time (31 Aug): 27 March 2051.") and why: "The plan couldn't run this time: …", or "This month's date isn't ready yet. The plan works it out when you open it."

  This is the monthly moment the app is built around: recording the month's answer is what the check-in is for. *Done* can close the confirmation while it runs; the answer is still recorded.
- **On iPhone** the confirmation is the answer, as Today's card once it's recorded, *What changed* and the next milestone; nothing else.
- **A past check-in** shows, under "Saved a past check-in (31 Mar 2024). The answer isn't recorded for past dates.", *What moved it*: net worth and its change ("312.480 € ▲ +4.210 €"), a bar each for what you saved and what markets did, what was saved as time ("You saved 1.500 €, about 2½ weeks of expenses. Markets added about 7 more.", see [Today](#today), *Saving as time*), and when markets took 5% or more of net worth, a word of perspective, "Markets took 8%. Months like this are part of the 9 in 10 futures your plan already counts." (`MarketPerspective`). Then the next milestone, on a card of its own: "⚑ Next: 5 years of spending, 80% there."
- **Notes.** Saving schedules the notes again ([Notifications](#notifications)): the month's note is answered, and the next one counts from this check-in.
- ⌘S saves on the Mac and iPad.

## Accounts

- **The page.** Net worth, then the accounts in their groups: Cash, Investments, Crypto & gold, Pension, Property, Debts. What you hold, the latest transactions, and *Add files* and *Month by month* are a column beside them on a wide page (820 pt or more), and under them on a narrower one. A group's row in the sidebar opens that group's accounts alone.

  ```
  Accounts                                                        +  👁
  ╭────────────────────────────────────────╮ WHAT YOU HOLD  By kind of asset
  │ Net worth                              │ ╭─────────────────────────╮
  │ 312.480 €                              │ │ ▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇ ▇▇▇ ▇ ▇ │
  │ +4.210 € in September   +14% this year │ │ ■ VWCE    73%  71.300 › │
  │ ╱‾‾‾‾‾‾‾‾‾‾‾‾‾‾                        │ │ ■ Cash    13%  12.990 ⌄ │
  │ [ 1 year | 3 years | All ]             │ │ Prices     from 30 Sep ›│
  │ Chart in today's EUR ⌄                 │ ╰─────────────────────────╯
  ╰────────────────────────────────────────╯ LATEST TRANSACTIONS Search all
  ╭────────────────────────────────────────╮ ╭─────────────────────────╮
  │ ● Cash                          12.990 │ │ Supermercato     −64,20 │
  │ Conto deposito    ╱‾   +410      8.200 ›│ │ Affitto         −850,00 │
  │ Conto Fineco      ╲╱ [Update]    4.790 ›│ ╰─────────────────────────╯
  │ ◷ From August                          │ ╭─────────────────────────╮
  ╰────────────────────────────────────────╯ │ 📄 Add files           ›│
  ╭────────────────────────────────────────╮ │ 🗂️ Month by month      ›│
  │ ▣ Closed                           1 ⌄ │ ╰─────────────────────────╯
  ╰────────────────────────────────────────╯
  ```

  - **Net worth** heads the list, on one card: net worth today, animating when it changes; under it the change at the last check-in ("+4.210 € in September") and this year's ("+14% this year"); the chart, a single line, read by dragging across it, over *1 year*, *3 years* or *All*, which every account's chart shares and the device remembers; and *Chart in today's EUR* or *Chart as recorded*, a quiet menu under it (shown only when the library has inflation values; remembered on the device). In today's money, each month's net worth is turned into today's prices with the base currency's inflation index; the amounts over the chart stay as recorded, and VoiceOver names the chart "Net worth in today's EUR". It's all or nothing: when the index has no value for a month shown (before its first value, or a gap between two), a line half in today's money would step where the values start, so the chart stays as recorded, the menu says so and is off, and a note under the chart names the months ("Shown as recorded: Mar – May 2024 have no inflation values yet.") with *Fill In Past Prices…*, which fetches the missing index months. Months after the index's latest value use it, since an index is published with a delay. When the plan leaves something out, a last line says what: "Your plan counts 97.330 €. Casa and Mutuo stay out of it." Not shown while searching.
  - Each **group** is a card: its color, its name and its subtotal at the top, then all of its accounts. Groups don't collapse.
  - Each **row** shows the name with the institution under it, how the value changed since the check-in before, and the value. On a wide page the line of the last year is beside the name, and the change and the value have a column each; on iPhone the change is under the value. A long name wraps; nothing is cut short, and the value stays on one line. An account you updated today says "Updated today" in place of its institution.
  - A **stale** row says from when its value is ("◷ From August") and has *Update* ([Update](#update)) in place of its change.
  - **Stale** means the latest value is older than the threshold (45 days by default; Settings › Check-ins & prices, [Settings](#settings)). An account that holds nothing (a zero balance, or no cash and no quantity) has nothing to check in, so it's never stale: not in the list, the sidebar, its detail or what's to do. An account that records trades is as new as its latest trade, or as the day you last said that it had none (`noTradesThrough`). One you said has no new value yet isn't stale until the day it asks again (`asksAgain`).
  - **Closed** is one line at the bottom with how many there are, closed at first. It opens in place into a row per account, with when it closed and where its money went ("Closed 30 Nov 2025 · went to Conto Fineco"), and the device remembers whether it's open. A search shows the ones it finds.
  - An account's context menu has *Edit Account…* and *Close Account…*, a closed one's *Reopen Account*.
  - **What you hold** adds up what's in every account: each instrument, all of your cash, and each account that isn't split into parts, the largest first. One strip shows their shares, then a row each with its color, share and amount, five of them before *N More*. One in a single account opens there; one in several opens into its accounts. *Prices*, at the end, says from when the latest price is and opens [the instruments](#accounts).
  - ***By Kind of Asset*** opens the same money as horizontal bars with values and percentages; a donut would be harder to read. *Group by* switches between asset class, account group, currency, institution, and liquid vs locked, and the device remembers it.
    - *Asset class* splits holdings by their instrument's mix and balances by the account's mix, and shows debts as their own bar.
    - *Currency* is where each part is priced; bitcoin in a euro wallet counts as dollars.
    - *Locked* is pension funds, TFR, property and belongings, and the mortgage secured on the property.
  - **Latest transactions** are the last three over every account, each opening itself. *Search all* is every account's transactions with a search ([Searching transactions](#searching-transactions)).
  - **What's to do** is Today's card ([Today](#today)) with what's about accounts and what no row says: a check-in that's due, trades with problems, and prices that are missing. With nothing to do it isn't shown. *Month by month* says how far the month is: "December: 1 of 5 up to date".
  - The toolbar has *New Account* and the eye.
- **Account detail.** Each account's page has the same cards in the same order, and leaves out the ones that say nothing about its kind.
  - **Layout.** Under the account's name, its group and its institution ("Cash · FinecoBank"; on the Mac, the window's subtitle). Then its value, this year, what it's made of, and *About this account*. On a wide page (820 pt or more) the year's tiles and *About this account* are a column beside the rest.

    ```
    Directa                                                      ⋯  👁
    Investments · Directa
    ╭────────────────────────────────────────╮ ╭─────────────────────────╮
    │ 57.410 €                      [Update] │ │ You put in           💰 │
    │ +1.319 € in September                  │ │ 9.000 €                 │
    │ Prices from 30 Sep                     │ │ this year, 1.000 € a    │
    │        ╱‾‾‾‾╲╱‾‾‾                      │ │ month                   │
    │ ╱‾‾‾‾‾‾ ┄┄┄┄┄┄┄┄┄┄  ┄ What you paid    │ ╰─────────────────────────╯
    │ [ 1 year | 3 years | All ]             │ ╭─────────────────────────╮
    ╰────────────────────────────────────────╯ │ Markets added        📈 │
    WHAT IT HOLDS           gain since you bought│ 4.120 €                 │
    ╭────────────────────────────────────────╮ │ this year               │
    │ VWCE                         57.098 € ›│ ╰─────────────────────────╯
    │ 412,5 shares · Stocks         +8.898 € │ INCOME AND GAINS   See all 3
    │ ▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇                    │ ╭─────────────────────────╮
    │ Cash                           312,10 €│ │ 2026 …                  │
    ╰────────────────────────────────────────╯ ╰─────────────────────────╯
    LATEST TRADES                   See all 20 ╭─────────────────────────╮
    ╭────────────────────────────────────────╮ │ About this account    ⌃ │
    │ + Bought 10 VWCE           −1.352,50 €›│ │ In your plan, at any age│
    │ ↓ Paid in                    +200,60 € │ │ Kind          Brokerage │
    ╰────────────────────────────────────────╯ ╰─────────────────────────╯
    ```
  - **Its value.** The value, how it changed at its latest check-in ("+1.319 € in September"), and how far it goes: "Prices from 30 Sep", "Complete through September" for a bank's lines, "Counted on 12 Sep" for a wallet, or in the warning color with a clock "Last value in July". *Update* ([Update](#update)) is beside it, filled when the value is old. A loan or mortgage says "Left to pay" and a credit card "You owe" over what's owed, without a minus; paying some of it off is good news, in green.
  - **In the account's own currency.** The value, its change, the chart and the values are in the account's currency, which needs no exchange rate: a dollar account in a euro library shows `0 US$`. Under the value, its value in the base currency at the day's rate, or "Value in EUR: rate missing".
  - **Its chart**, over *1 year*, *3 years* or *All*, the choice net worth's chart shares; a span longer than the account's history isn't offered. Under the value a dashed line shows what was put in, so what lies between them is what the account grew by; its name is over the chart: "What you paid" for an account that records trades (the cost of what it holds, with the cash), "Without markets" for a pension fund and others whose values say what was paid in, "Without interest" for savings. The callout gives both, and what was put in or taken out since the value before. The value axis starts at zero with round ticks, except where both lines start at the same value: there it starts near the lowest one, so the part between them can be seen. A debt's line falls as it's paid off. The callout stays inside the chart. A closed account with a single value has no chart.
  - A value that can't be worked out (a price missing, or the rate for a position priced in another currency) is a gap in the line, never a zero. A note under the chart says what's missing and when, with *Fill In Past Prices…*: "Some values can't be shown: prices for Gold coins are missing for Mar 2023 – Sep 2025." For an account in another currency, it also says when net worth leaves it out: "Net worth leaves out this account's values for Jun 2018 – Dec 2021: exchange rates for US$ are missing." As on Ahead's chart, a note points out values that use a price more than 31 days old.
  - **This year**, as tiles ([Tiles](#tiles)): what you put in ("You put in", "You moved in" for savings, "You paid in" for a pension fund, "Paid off" for a debt; "this year, 400 € a month" when each month has a value and all are the same) and what it grew by ("Markets added", "Interest", "It gained" for a home). Both count from the last value of the year before (`AccountGrowth`), "since 10 Mar" when the account is newer; a figure of zero has no tile. A loan or mortgage has *At this pace* too: the month of the last payment, when what was paid off over the last year is paid every year.
  - **In and out**, for a current account, in place of the tiles: what came in and went out in a month and what was put away, over two bars for each of the last twelve months. A tap on a month reads it.
  - **What it's made of:** an account that records trades shows what it holds and its latest trades ([Trade history](#trade-history)); one with a bank's lines its latest four transactions with *Search All*; every other one, savings too, its latest values: "Month by month" for savings and debts, else "Its values". A value says what it records, "400 € moved in, 100 € interest", "650 € paid off", "3.000 € paid in, markets +1.200 €", and *See All* opens every one of them.
  - **Every value** is a page of its own, by year on iPhone and a table on the Mac: date, value, what the kind records, note. Swipe or right-click one to delete it (the confirmation says what that does to what the next value saved). An imported value is read-only: a wrong one is fixed in its file and imported again. Without values: "No values yet. Import a file for this account: a bank statement, a broker's export, or a spreadsheet you keep for it." A current account's page has them under *About this account*.
  - A cash or savings account's values show what they record: money in, money out, a savings account's interest, and what moved between your own accounts, the part of the change those don't explain (saved − money in − the one-off + money out; [ACCOUNTS.md](ACCOUNTS.md#moved-between-your-accounts)). A value from before money in and out were recorded (an account's first, or an older one) shows what it saved alone. A note under the list says what *moved* means.
  - **About this account** is one row that says what the account counts in ("In your budget and your plan", "In your plan, from age 67", "Open from May 2016 to November 2025") and opens in place, open at first on a wide page: kind, institution, country, currency, its tax on withdrawals for an asset plans count that has one ("Tax on withdrawals: 15%"), how it's recorded, its asset mix, whether it's in net worth, your plan (and from what age) and your budget (not for a closed one), when it opened and closed, tags and notes. A cash or savings account adds what came in and went out over the last twelve months, when anything did.
  - **⋯** in the toolbar holds what's done now and then: *Edit Account…*, *Add Trade…*, *Type a Past Value…*, *Add Files…*, *Close Account…* or *Reopen Account*, and *Delete Account…*.
  - **Empty accounts.** Once an open account has held nothing for longer than the staleness threshold, it isn't called stale; instead: "This account has been empty since 1 Jan 2022. Close it?" with *Close Account…*, which opens the Close sheet on that day.
  - **A closed account** says when it closed and where its money went ("Closed 30 November 2025", "Its money went to Conto Fineco.") in place of its value, with *Reopen Account* under its chart.
  - **Typed values.** An open account that takes typed values ([ACCOUNTS.md](ACCOUNTS.md#typed-values): set to *Typed by you*, or a starting estimate) has *Type a Past Value…* under ⋯, for a day before today; today's value goes in with [Update](#update). It opens a sheet, *Type a Value*, half height on iPhone: the date (today by default, never after today, nor after the account closed), the balance, prefilled from the last value (*Owed* for a loan or mortgage, typed as what's owed), and the last value with its date. After the account's first value, **Since the last value** asks what moved, each field required and empty until typed, 0 when nothing moved: *You added* (*Paid in* for a pension fund or TFR) for an investment, pension, property or other account, with "What you put in since the last value, less what you took out. The rest of the change is markets. If nothing, type 0."; *Came in*, *Went out* and *Interest* for savings, with "Came in and went out are money from and to outside your accounts, such as pay and bills; moves between your own accounts don't count. If nothing, type 0." Starting estimates, belongings and debts ask for the balance only. A date that already has a value says "There's already a value on this date. Saving replaces it."; a date before the opening date says "Saving moves the opening date from … to …". Save writes it as a `manual` value, with a `typed-value` backup, and waits for the write. When something is missing or can't be saved, it says what at the top of the sheet and scrolls there. Tapping a typed value (double-click or *Edit Value…* on the Mac) opens the same sheet as *Edit Value*, which keeps its note. The footer of its values says "Values come from your imports and what you type. Tap a typed value to change it, or swipe a wrong one to delete it."; without values, "No values yet. Update the value, or import a file for this account."
- **Add account.** A sheet:
  1. Pick a kind from a grid of icons.
  2. Enter the name, institution, currency, country and opening date. The opening date is today by default; the hint says "Set it to when you opened the account, to add its history."
  3. **Plans:** whether it counts in net worth and in plans and, for an asset counted in plans, **Available only from an age** with a stepper ("Available from 65"): money plans can't draw on before then, such as a pension fund ([PLANNER.md](PLANNER.md#the-model-in-brief)). A pension fund starts at 65, every other kind at any age, until you change it; the footer says "Money available only from an age, such as a pension fund, can't pay for the years before it." A tax pot starts in neither net worth nor plans, and its footer says "Money you set aside for a tax bill is owed, so net worth and plans leave it out. What you put in counts as tax: what came in is after it, and it isn't spent." Changing the kind changes either default until you set it by hand. The account's editor has the same fields.
  4. **Taxes** (an asset counted in plans): *Tax on withdrawals*, in per cent from 0 to 100, empty by default (`withdrawalTaxRate`): the share of every amount plans take from the account that goes to tax, in place of the tax on investments ([PLANNER.md](PLANNER.md#the-model-in-brief)). The footer says "The share of every amount plans take from this account that goes to tax, in place of the tax on investments, such as for a pension fund taxed when it pays out. Leave it empty for an account taxed only on its gains." Emptying it clears the rate; while plans leave the account out the field is hidden and the rate is kept. Changing the account to a debt drops it, and plans ignore a rate that a debt's file holds. Editing the account shows the same field.
  5. **Loss of value** (belongings): *Loses a year*, in per cent, empty or 0 for none (`depreciation`). Changing the account to another kind drops it. Between its values, its value is estimated from it, and the loss it gives is lost value, neither spent nor saved; the next value imported or typed corrects the estimate, and only the difference is saved ([PROGRESS.md](PROGRESS.md#data-this-needs-from-day-one)). Editing the account shows the same field.
  6. **Values** (every kind but a current account, a credit card or a tax pot): *From imported files* (the default) or *Typed by you*, as in Edit account below. An investment account typed by you is recorded as a balance.
- **Edit account.** The same fields, with the kind as a picker. *Include in the budget* says whether what goes in and out counts in [Budget](#budget) ([ACCOUNTS.md](ACCOUNTS.md#on-and-off-budget)); a new account asks it too, and the kind decides what it starts as and whether it's asked at all. For every kind but a current account, a credit card or a tax pot it has **Values**: *From imported files* (the default) or *Typed by you* (`values`, [ACCOUNTS.md](ACCOUNTS.md#typed-values)), changeable any time, with a footer that says what a typed value records besides the balance: for savings "Each value you type after the first also asks what came in, what went out and the interest since the last one, so So far keeps counting them."; for an investment, pension, property or other account "Each value you type after the first also asks what you added since the last one, so the rest of the change counts as markets."; for belongings and debts "Typed values are balances only." An investment account with trades doesn't show it; one without switches to a balance when typed. A starting estimate doesn't show it: it takes typed values until it's closed. Changing the kind to one that doesn't take typed values drops the choice.
- **Close account.** A sheet asks for:
  - the closing date;
  - "Where did the money go?", which sets the successor account;
  - a short explanation: the account keeps its history, stays in every chart up to that date, and leaves check-ins.

  Reopening is one button. Deleting is for mistakes only, sits at the bottom in red, and asks for confirmation.
- **Prices** (from the accounts' page, or an account's positions) lists the instruments: name, ISIN or ticker, currency, unit, asset mix, and price source. A new instrument's kind sets the unit, asset mix and price source that usually go with it, as the importer proposes them ([IMPORT.md](IMPORT.md)): a fund, an ETF or a stock is equity; a precious metal is gold, in grams, priced from gold-api.com, unless its name says another metal. Each row shows the latest saved price with its date and source, with a small clock when it's older than the staleness threshold. A footer says: "Prices are also fetched at every check-in. Net worth uses the price on or before each check-in's date. Fill In Past Prices fetches those missing for earlier dates."
  - **Update Prices** (toolbar; pull down on iPhone) fetches today's price of every instrument an open account holds that has a price source, the FX rates that value them in the base currency, and the months the library's inflation indices are missing (as a check-in would: an *Inflation* section, "Added Sep 2026." or "No new months published yet."), and saves them for today in one edit. An index value is only added, never replaced. A banner shows the progress, then the outcome; *Details* lists each instrument as updated, unchanged, failed (with the reason) or kept. A failure doesn't stop the others. A price typed in by hand for today is kept, as in the check-in, unless you choose *Update* on its row. Instruments typed in by hand or not held in an open account are skipped; a row's *Update Price* fetches one anyway.
  - **Set Price…** (on a row, or in the editor) types a price in by hand: the date (today by default), the amount, and the currency (the instrument's by default). It's saved as a `manual` price, which *Update Prices* doesn't replace.
  - **Fill In Past Prices…** (toolbar; the overflow menu on iPhone) fills in the past: every date a position is valued on without a price for that day (each value, and the month ends it carries over to in months without one of its own), the exchange rates those dates need, and the missing inflation months.
    - A sheet lists what's missing: each instrument with where it comes from, its date range and count ("Gold coins · gold-api.com · XAU · Oct 2015 – Sep 2026 · 132 dates"), then the rates and inflation, then **To type in**: instruments without a price source.
    - **Fill In** fetches with a progress bar: each instrument's whole range is one request, then one per currency and index ([PLAN.md](PLAN.md#prices-and-fx)). Metals' past prices come from their futures on Yahoo Finance (`GC=F` for gold), within about 1% of spot; crypto from Yahoo's pairs (`BTC-EUR`).
    - Then each line shows how many dates it got and from where: "12 of 12 · Yahoo Finance · GC=F (history)", or "gold-api.com · XAU back to Sep 2026, Yahoo Finance · GC=F (history) before". What's left is listed with its dates and the reason, never skipped: *Set Price…* opens on one of its dates, and *Choose a Price Source* (or *Change Price Source*) opens the instrument's editor; *Check Again* fills in again after that.
    - The records are saved in one edit into their month files, after a `fill-history` backup. Nothing already saved is replaced: not a price typed in, not one from an import, not one fetched before.
  - The editor's *Test price fetch* saves nothing by itself. For an instrument that exists, a successful test offers *Save price*; a new instrument's tested price is saved with the instrument. The symbol's placeholder follows the source: "Yahoo ticker, e.g. VWCE.DE", or for crypto the pair in the instrument's currency, "BTC-EUR".
  - **Find…** (next to the symbol, or *Find on Yahoo Finance…* for an instrument typed in by hand) searches Yahoo Finance by the ISIN, else the ticker, else the name, which can be changed before searching again. Each listing shows its symbol, name, exchange, kind and currency ("XETRA · ETF · EUR"); the first in the instrument's currency is marked *Best match*. Choosing one sets the price source to Yahoo Finance with its symbol, and *Test Price Fetch* tries it. Only what's searched for leaves the device. A listing's currency is Yahoo Finance's when the search gives one, else that of an exchange where nearly everything trades in one currency (XETRA and Milan in EUR, New York in USD); London, which lists in several, has none (`SymbolCandidate.likelyCurrency`).

### A wallet

Cash has an account of its own, a [wallet](ACCOUNTS.md#the-wallet). Its page has two ways to say where the cash went: *Paid in Cash*, the filled button under what's in it, and *Count your cash*. Its value is the last count; once something came or went since, "135 € now, with what came and went since" is under it. Among the kinds of account it's *Cash wallet*, beside *Crypto wallet*.

#### Paid in cash

The amount, on large keys on iPhone and iPad and in a field on the Mac, then *What was it for?*: tapping a category saves it. It's today's, or another day's since the wallet was last counted. The page then says where it went, with *Undo*, and takes the next one. Three more places open it in a sheet: the *Paid in cash* widget, + on [Budget](#budget) (with its name, *Paid in Cash*, on the Mac), and ⌘⇧P. With one wallet it opens at once, with several with a menu for which, and without one it offers *Add a Wallet*.

#### Counting your cash

"How much cash is left?", to type or drag, over what the wallet had at the last count, what came from the machine since and what's been said already.

- **What you spent in cash** follows from it. What no transaction says is spread over the categories cash went to most in the last three months, in whole amounts. A slider changes each, *Add a Category* gives another one what's left, and the rest is *Not sorted*.
- **More than there should be** says so, and that cash taken out may not be here until the bank's file is. It's saved as counted.
- *Save the Count* saves today's balance, and a transaction for each category.
- The sliders aren't there while amounts are hidden, since where they stand says how much.

### One holding

What tapping a holding on an account's page opens.

- **What it's worth**, how much it grew over what you paid, and its price since you first bought it as a line. The dashed line is what you paid on average, when both are in one currency. A split starts the line again, since the price before it was for another number of shares.
- **How many you hold, the average cost, the latest price** and, once the plan has a tax on investments, the tax if you sold it all.
- *Add Trade*, *Set Price…*, and the holding's trades. The pencil edits the instrument.

### Adding a trade

- **What**: *Buy*, *Sell*, or *More*: a dividend, money in or out, interest, a fee or a tax.
- **Of**: the holding the page was opened from, else the one bought last. *New Instrument…* adds one.
- **How many**, in a field with − and +, over how many you bought last time.
- **The day, the price that day** (the latest known one until you type another) **and the fee.** A buy, a sale, a fee or a tax can be paid from another account, or into one ([TRADES.md](TRADES.md)). It starts as the last purchase was.
- What it comes to, at the day's exchange rate, and how many you hold afterwards: "330 shares afterwards".

### Searching transactions

*Transactions* on the page of an account that keeps the bank's transactions: all of them, newest first, with a search over the bank's text, notes and categories. On top is how many there are and what they add up to. Fifty show first, and *Show More* says how far back the rest goes. *Search all* on Accounts shows every account's the same way: each row names its account, and what they add up to shows only while they're all in one currency.

## Adding history

Accounts added in the app open on the day they're added, unless you set an earlier opening date. Their past values come from files, or for an account whose values you type, from *Type a Past Value…* on an earlier date ([ACCOUNTS.md](ACCOUNTS.md#typed-values)), which moves the opening date back when it's before it.

- **Import.** For existing accounts, the import's *Accounts* step links the names in the file to them, and the profile remembers the match. Values from before an account's opening date propose to open it on the first of them, applied unless you reject it ([IMPORT.md](IMPORT.md#matching-accounts-and-instruments)).
- **A past check-in.** Pick an earlier date in the check-in's date panel: its import reads statements through that date, and its prices are fetched for it. Yahoo Finance (crypto too, through its pairs such as `BTC-EUR`) and Frankfurter (ECB) have history. gold-api.com only has today's price, so a metal's price comes from its futures on Yahoo Finance, and the price list says so: "Yahoo Finance · GC=F (history)". Values saved after the date stay as they are, and a banner says it's a past check-in: between two you have, or before your first. What a date is, is worked out when the check-in begins on it, so the values it saves there don't make it an edited one.

**Past prices.** Whichever way history arrives, its positions only have the prices it brought: a spreadsheet's price columns, what a past check-in fetched. Gold bought years ago would otherwise stay at its purchase price in every month since. *Fill In Past Prices…* fetches the rest ([Prices](#accounts)); the import's Done step offers it ("12 past values have no price for XAU"), and so does a note under a chart that uses old prices.

**Saved after an inserted value.** What a value saved is worked out from the value before it, except on an account that asks for it (pension funds, TFR, property, other), where it's recorded. So when a value is added before another one of the same account, or one is corrected, moved or deleted, what the next value saved follows, and a recorded one stays. Money in and out ([PROGRESS.md](PROGRESS.md#money-in-and-out)) stay as they are: the confirmation for deleting a value asks to check them on the value after it. An import adds values the same way, and undoing it puts them back ([IMPORT.md](IMPORT.md#preview-conflicts-and-undo)).

**Answers and baselines are only recorded for the latest check-in.** The plan runs on today's data, so re-running it for a past date would record a made-up answer for a past check-in and a made-up January plan for its year. A check-in dated before the library's latest one records neither, and its confirmation says: "Saved a past check-in (31 Mar 2024). The answer isn't recorded for past dates."

## Update

*Update* brings an account up to date today. It's on every open account's page beside its value, on the stale rows of [Accounts](#accounts) and of what's to do on Today, and on *Month by month*. The sheet asks only what the app can't know (Tracker's `AccountUpdate`):

| The account | It asks | Its answers |
| --- | --- | --- |
| Its holdings are known (it records trades, or its values list them) | "Any transactions?" "Bought, sold, paid in or taken out since 30 Nov." Under it what it holds, *Prices since then* and *Worth today*, with today's prices fetched when *Fetch prices at check-in* is on | **No Transactions**, *Add One* (the trade form; then *Nothing Else*), *Add Its File* |
| A plain balance: savings, a loan or mortgage | "What's the balance now?", or "What do you owe now?", with the one it had filled in | **Still 3.000 €**, or once it's typed over, *Interest* (savings) and what moved, and **Save 3.200 €**; *Add Its File Instead* |
| Only its total is known: a pension fund, a home, investments without holdings | "What is it worth now?", empty, then what you paid in, filled in with the usual but never more than the gain, and *Markets* for the rest | **Save**, *No New Value Yet, Ask Next Month* |
| A current account, card or tax pot | "Bring in its transactions" | **Add the Bank's File**, *No Transactions*, *Type the Totals*: the balance, what came in and what moved to your other accounts, so what's left was spent |
| A wallet | "How much is in it?" | *Count Your Cash* |

- From what's to do and *Month by month* it goes through the accounts that need something, "1 of 3", with *Skip*.
- **No transactions isn't no change:** prices still move what an account holds, so its value follows them.
- An update isn't a check-in. The value it writes says so (`betweenCheckIns`), so it doesn't close a month, record an answer or add a bar to So far; net worth and the plan use it at once. A check-in on that day makes it a check-in's.
- A balance or worth typed here sets the account's values to *Typed by you* ([ACCOUNTS.md](ACCOUNTS.md#typed-values)), so its page offers *Type a Past Value…* from then on.
- *Undo* takes an update back, from what's to do, the account's page or *Month by month*, until the day ends or the app quits. What was changed since stays.

## Month by month

*Month by month*, from the accounts' page, shows where every account stands.

```
December so far                         1 of 5 up to date
  Conto corrente     From November                Update
  Conto deposito     ✓ Same balance, checked today  Undo
  Directa            From October                 Update
  Fondo pensione     Still from September, asks again 26 Jan  Update
No transactions in Directa and Oro

EARLIER
  November 2026      All done · Fondo pensione not updated · saved 1.346 €  Open ›
  October 2026       1 of 5 to do                                          Check ›
```

- **December so far** has every open account since the last check-in (Tracker's `AccountStanding`): up to date, keeping its value until you change it (a home, belongings, or nothing in it), or from an earlier month, with [Update](#update). One whose bank lines are in the app opens them with *Lines*. When two accounts or more hold what the app can price and have nothing new, one tap says that there were no transactions in any of them.
- **On a wide page** there's a place to drop files, and a table of what each account was worth at the last four check-ins and is today. A value from before its month is amber, with the month it's from.
- **Earlier** has a row for each check-in, newest first, six of them before *Show Older Months*: how many of its months are left to do, or what it saved, and the accounts that got nothing new. It opens the check-in's months.
- **Add Files…** in the toolbar opens the import with as many files as you have, of any month ([Add past statements](#add-past-statements)).

### A check-in's months

A check-in's months check the money that went through your cash and savings accounts and tax pots (IMPORT.md, "Your months"), and list the brokerage months.

- A month opens at the closing balance of the month before. It's **done** when its lines add up to the bank's balance and every line is checked, when its totals were typed, or when it has a balance alone.
- A month not done offers **Import CSV…** and **Type Totals…**. Any other opens **its lines**, also a past month: fixing one changes what it saved, and the months after it follow, since each opens at the balance before it.
- An account brought up to date between two check-ins has its month in parts, since each part opens at the balance before it: the lines through that day are a row of their own, "Through 18 Dec · 4 lines to check".
- It shows what came in, was spent and was saved, as the savings rate counts them.
- **On iPhone** each row ends in one word: *Start*, *Fix*, *Check* or *Open*. *Start* opens the month, which asks how to fill it in: "Opens at 412,30 €. How do you want to fill in October?", with a card for *Import CSV* ("Your bank's export for the month. Every line is kept, to check one by one.") and one for *Type Totals* ("Four numbers from your bank's app, when there's no CSV.").

### Import CSV

The bank's CSV for one account's month, read as a statement of that account through the check-in's date, in a sheet: the file, the account, how it's read (*Change How It's Read…* opens the import's reading sheet), the balance before its first line when the file has no balances, and anything that stops it. *Import* writes its lines and values as the Import page would ([Import](#import-mac-first)), then *Continue to the Lines* opens the month's lines.

### Typed totals

*Type Totals…* is for a month without a CSV, under "Revolut · October · opens at 412,30 €": four numbers from the bank's app, what came in, what was spent, the tax paid, and the bank's balance. The rest moved between your accounts, and the sheet shows it as one line ("The rest moved between your accounts +300,00 €"): it's neither income nor spending. *Save* keeps the balance, what came in, the spending and the tax.

### A month's lines

One account's month: its lines in date order, each with the bank's text and its amount, then its date and what it is (a chip: Income, Spending, Tax, Moved to *account*, One-off, Interest for an account that records it, Not counted): "3 Oct · Moved to Directa?". A suggestion's chip is dashed, with a question mark, until it's checked. A spending line with a category has its badge beside the chip ([Spending categories](#spending-categories)). Filters: All, To Check, Not Sorted (spending without a category), Spending, Moved, Removed.

On iPhone the screen is one column: a banner saying whether it adds up, the filters *All*, *To Check* and *Not Sorted*, the lines (two lines each, without notes), then *Does it add up?* with the bank's balance and the months after it. *Add Line* is the + in the toolbar and *Import CSV…* is in its menu; the one button at the bottom is *Accept N Suggestions*, while there are any. A month whose totals were typed shows them instead of lines, with *Change Totals…*.

- **Does it add up?** The opening balance, plus money in, less money out, is the closing balance the lines lead to; beside it the bank's balance on the check-in's date, which can be typed. A month that doesn't add up says by how much: a line is missing, listed twice, or a balance was typed wrong. When it's off by exactly one payment that two imports may have written differently, it offers *Check a Payment That May Be in Twice…* ([Changed on two devices](#changed-on-two-devices)).
- **A line** opens its editor, beside the lines on the Mac and iPad and as a sheet on iPhone: buttons for what it is; for money moved, to which of your accounts (it's saved right away, not spent); for spending, its category, chosen from the badges of the visible categories (the line's own too, even when hidden; tapping the chosen one again clears it), or *New…*, which asks for a name and an emoji, adds the category to the library at once and chooses it; *The same for the other N lines* from the same words this month, and *Remember it* for the next statements (a rule in the account's import profile, when it has one); a note; *Remove Line* for one listed twice, or *Restore Line*; and *Confirm*, which checks it.
- **Add Line** types in one the bank's export left out: its day in the month, money in or out, the amount, the bank's text and what it is. It's confirmed.
- The side shows the month's totals (came in, interest, one-offs, tax, spent, moved, saved, the one-offs with it, and the savings rate, which leaves them out) and, for a past month, the months after it, which follow a change.

### A brokerage month

A brokerage, crypto or metals account that records its trades has a row in each check-in's months too ("Cash adds up · 2 trades", "1 deposit to add", "Cash off by 19,75 €"), which opens its month ([TRADES.md](TRADES.md#a-brokerage-month)):

- **What the month did**: what the account opened at, what you put in, what markets did and what it closed at.
- **A deposit to add**: "Conto Fineco moved 1.500,00 € to Directa on 3 Oct", with *Add as Deposit*, for money a statement moved to the account that it has no deposit for.
- **Trades**: the opening cash, then the month's trades as the account's page lists them. Right-click or long-press one to delete it.
- **Does the cash add up?** The opening cash and the trades lead to a cash; the broker's cash on the check-in's date is typed beside it, and the month says whether it adds up or by how much it's off. The month still to come takes it at the check-in.
- **Holdings** at the month's end: each instrument's quantity, price and value, then the cash.
- *Import CSV…* opens the import with the broker's file; its types step asks once what each of the broker's words is, and remembers them for the next file ([IMPORT.md](IMPORT.md#types)). *Add Trade* types one in: a buy, a sale, a deposit, a withdrawal, a dividend, interest, a fee or a tax; the instrument, chosen from a picker, or *New Instrument…* with its price source (pushed on iPhone and iPad, a sheet on the Mac); the quantity in its unit ("sh"), the price and fees in their currency, or the amount; and the cash it moves.
- **On iPhone** the month is shorter: a deposit to add ("Conto Fineco moved 1.500,00 € to Directa on 3 Oct", *Add as Deposit*), the broker's cash ("Directa says on 31 Oct", typed in its field, with "Cash adds up" or how much it's off under it), the trades, and one row, "Holdings and value 62.255 €", which opens the account. *Add Trade* is the button at the bottom; *Import CSV…* is in the ••• menu.

### Add past statements

Years of statements at once: *Add Files…* on *Month by month* opens the import's *Files* step, with every account's files listed and their accounts found ([Import](#import-mac-first)). When the files reach back before the library's first check-in, a card under *Between these files* (a section on iPhone), "Before your first check-in (Jan 2024 – Jan 2026)", asks "How often should past check-ins be added?": *Monthly*, *Quarterly* or *Once per File* ([IMPORT.md](IMPORT.md#values)); on iPhone it's one row, "Past check-ins  Quarterly ›", with the three behind it. A past check-in records your balances on its day. Under it, what the choice adds: "25 past check-ins, with balances from the files. Your history shows every month, and a missing line is easy to find."; "8 past check-ins: one at each quarter end, and at the end of each file. A third of the checking, and a missing line shows up within 3 months."; or "3 past check-ins: one at the end of each file. The least checking, but a missing line can only be traced to the whole file." Each file's last month end always gets one, so the next file follows on from it. Then a row for each check-in added ("Mar 2025 · 58 lines · off by 12,40 €", "adds up", "no balance before to check" for an account's first value, or "No lines") and how many add up ("7 of 8 add up; Jun 2025 is off by 12,40 €."), as importing would leave them. Under *After your first check-in*, the library's check-ins the files reach: "Feb 2026 – Sep 2026: your 8 check-ins stay as they are. The lines fill in what came in and went out between them.", and how many of them add up. Then the check-ins the files add there, on days without one (month ends, and a file's own last day): "Mar 2026 – Jun 2026: 2 new check-ins, with balances from the files.", with a row each, as before the first. Each added date then has its months, as any check-in does.

## Trade history

A brokerage, crypto or metals account records its **trades** ([TRADES.md](TRADES.md)): its holdings, average cost, cash, realised gains and income follow from them. Its trades come from the broker's exports ([IMPORT.md](IMPORT.md#broker-transactions)), or are typed on its month ([A brokerage month](#a-brokerage-month)); the app doesn't edit one. New accounts of those kinds record trades; nothing switches an account back to a balance.

An account that records trades shows on [its page](#accounts) what it holds, its latest three trades, and the latest year of its income and gains. *See All* opens each on a page of its own.

- **What it holds**: per position its ticker, how much of it and what it is ("412,5 shares · Stocks"), its share of the account as a bar, its value and its gain since you bought it; then the cash. A position opens its own page, with its price, its average cost (*costo medio*: what was paid per unit, fees included) and its trades. On a wide Mac page they're a table: holding, quantity, average cost, price, value, gain.
- **Latest trades**: what happened ("Bought 10 VWCE", "Paid in"), its price, day and note, and the cash it moved. One of an instrument opens the position's page.
- **Every trade**, on a page of its own: grouped by month, newest first; each row shows the type's icon, what it was ("Buy 0,10383916 BTC") over its date, price and note ("1 Oct 2025 · at 101.437,76 €", the price in its own currency), and on the other side the cash it moved, with a sale's realized gain. A trade paid from outside the account shows what was paid or received, marked "paid from outside" (a sale: "proceeds paid out"); on the Mac the mark leads its note. At the largest text sizes the amount goes under the description. *Filter* shows one instrument or one type. Swipe or long-press a trade to delete it (the confirmation says what deleting brings in, e.g. a later sale now selling more than is held). On the Mac, a table (date, type, instrument, quantity, price, amount, note) as long as its trades, which scrolls with the page: right-click deletes.
- **Income and gains**, by year: realized gains, dividends, interest, fees and taxes, and the net; a sale whose cost is unknown is left out and said so. In the account's currency.
- **What needs a look**, as banners with the fix: a trade missing a price or amount, a sale of more than was held, an opening without cost, a missing exchange rate, a trade outside the account's dates, a value with a balance (which isn't used), and a statement that differs from the trades ("The statement on 30 Jun shows 12 VWCE; your trades give 10. Import the missing trade."). The fix is in the file: correct it and import it again, or delete the trade. A trade outside the account's dates offers *Edit Account…*. Today's what's to do points to an account with any of these ("Directa: 2 problems with trades").
- **Broker checks**, under every trade, in place of the values at check-ins: the values that record a broker statement, newest first. The account's other values only follow the trades, so they aren't listed. A statement is a value whose cash differs from what the trades give on its day ("cash 312,10 €", and "not in the trades +11,30 €", which counts as money added or taken out), or one that lists positions ("1 position listed, 1 differs from the trades"; [Reconciliation](TRADES.md#reconciliation)). An import of a broker statement records one. Swipe one to delete it; on the Mac, a table (date, cash, not in the trades, positions, note), where right-click deletes. Without any, the section isn't shown. The history chart, the header's change and the new-money ticks come from the Valuator (deposits and transfers on their own dates).

## Ahead

Ahead answers one question: what would change the date? It shows the plan. Its name is its menu (Base case ▾: the plans, then [*Compare Plans…*](#compare-plans), New Plan, Duplicate, Rename…, Set as Main Plan, then what every chapter shares, *Assumptions…*, *Target Mix…* and *Flexible Spending…*, then *Export Calculations…* under how the results shown were calculated, "Calculated at 09:41 with 2.000 runs" or "Not calculated yet", and Delete…, whose confirmation says "The dates it worked out at your check-ins stay in the library."). Then one page: your last Monday with the plan's chart to its end, [*Try a change*](#try-a-change), [*Your life ahead*](#your-life-ahead) and [*What your plan says*](#what-your-plan-says). On iPhone "Ahead" is the navigation bar's large title, as Today's is, and the bar holds the plan menu and the eye. On the Mac and iPad a header row holds "Ahead", the plan menu under it and how the results were calculated; the toolbar has *Calculate* (*Recalculate* once there are results) and the eye. *New Plan*, *Duplicate*, a day you pick, the levers, the ideas, *Keep as a New Plan…* and *Export Calculations…* come with [Plus](#plus); without it they open the paywall.

### Calculating

A plan calculates on its own, in the background. Ahead runs it 600 ms after the plan or the library last changed, when its results are missing or no longer fit, so a burst of edits runs once. Today runs the main plan when it has no results or they no longer fit, a check-in runs it to record the month's answer, what's being tried runs once it rests for a moment ([Try a change](#try-a-change)), and an edit sheet works out *With this change*. *Recalculate* (⌘R, and *Calculate* or *Recalculate* in the toolbar on the Mac and iPad) runs it on request. A plan whose last run failed isn't tried again on its own: it says why, with *Try Again*. Each plan keeps its own results while you switch between plans.

**Results are kept on the device.** Each plan's latest results (not those of a change being tried) are kept on this device, outside the library, so they show again the next time the app opens, without waiting: up to date when the plan and your accounts and prices are as they were, else dimmed until the plan has run again. They don't sync: each device keeps the results it calculated, and the library holds only what a check-in records (its answer, and the year's baseline). Results up to date with your accounts and prices are the latest answer, whatever date the plan starts from. When they're not up to date because the library changed, and the other device recorded an answer at a check-in they didn't see (one after the latest check-in when they were calculated), Today, So far and the widgets show that answer instead, until the plan is calculated again. An answer recorded at a check-in they saw doesn't: after a trade or an edited account they stay the answer until new results replace them. The plan menu says when they were calculated: "Calculated at 14:05 with 2.000 runs", with the day when it isn't today ("Calculated on 3 Oct at 14:05 …") and the year when it isn't this one. Results of an older version of the app's calculations aren't shown, nor results in another base currency than the library's (after it changed), and the system may clear the kept results when space runs low; the plan is then calculated again.

- **Before the first calculation.** The date header shows the answer recorded at the last check-in, while the plan runs; with nothing recorded, "Working out your date…", or "Your date shows here once the plan is calculated." when it can't run yet.
- **Not up to date.** Results that no longer fit the plan or your data (the plan was edited, a rename aside; your accounts or prices changed; a change is being tried) stay on screen, the date dimmed, until the run on its way replaces them. There's no banner. Results calculated before for exactly the current inputs, e.g. after changing an input back, show again at once, without a run.
- **Calculating.** While a calculation runs, its progress shows under the date, and the old results stay, dimmed:

  ```
  ┌──────────────────────────────────────────┐
  │ Calculating…                    [Cancel] │
  │ Earliest age · ages 38–75: 12 / 38       │
  │ ▇▇▇▇▇▇▇▇▇▇░░░░░░░░░░░░░░░░░░░░░░░░░░░░░  │
  │ Overall                             29%  │
  │ ▇▇▇▇▇▇▇▇▇▇░░░░░░░░░░░░░░░░░░░░░░░░░░░░░  │
  └──────────────────────────────────────────┘
  ```

  - The phase and its own bar, in the locale's numbers with tabular figures: "Earliest age · ages 38–75: 12 / 38" (most of the time: the chance at every age), "Simulating 1.234 / 2.000 runs" (the chosen age in detail), "Sustainable spending: step 4 / 16", "Needed to retire today: step 3 / 9", "Summarising". Then the whole calculation's bar. A first pass with fewer runs says "Estimating…".
  - **Cancel** stops it; the old results stay as they were. A check-in's calculation can't be cancelled here: it says "Working out this month's answer…".
  - Editing an input while it runs lets it finish; the plan then runs again for the edit. Cancelling instead would throw away a calculation, while it's usually seconds from done.
  - The same view shows on iPhone and Mac, and in the check-in's confirmation. Today's answer says "Updating 29%" meanwhile. The run of a change being tried shows only a spinner beside your last Monday.

### The plan

The plan reads as a life ([PLANNER.md](PLANNER.md#chapters)): your last Monday first, with the chart of your money to the plan's end, then what you could change, then the **chapters** of the life ahead. A chapter starts in the year the work you do changes, work stops, the first pension is paid, or retirement spending moves to another phase; everything else (another pension, a contribution, an event, a change of the target mix) belongs to the chapter it starts or happens in.

On iPhone, with a year off being tried:

```
┌──────────────────────────────────────────┐
│ Ahead                        Base case ▾ │
│ ╭──────────────────────────────────────╮ │
│ │ Your last Monday, with this          │ │
│ │                     → 9 months later │ │
│ │ November 12, 2040, at 52             │ │
│ │ Was February 13, 2040, at 51. In 9 of│ │
│ │ 10 futures your money lasts to 95.   │ │
│ │ ━ With this  ╌ As it is  ▇ Half  ░ 8 │ │
│ │  ▁▂▃▄▅▆●━━━━▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒   500k │ │
│ │ 30    40    50    60    70    80  90 │ │
│ ╰──────────────────────────────────────╯ │
│ ╭ 🏝️ A year off · 2031, no pay …    ⊗ ╮ │
│ ╰──────────────────────────────────────╯ │
│ Try a change                             │
│ ╭ 🎯 Stop on a day ─╮╭ 🎚️ Earn or spend ╮│
│ ╰───────────────────╯╰──────────────────╯│
│ ╭ 🏝️ Try an idea ───╮╭ 🐕 Add a cost ───╮│
│ ╰───────────────────╯╰──────────────────╯│
│ ╭ ⚖️ Stocks and cash╮╭ 🎲 How sure ─────╮│
│ ╰───────────────────╯╰──────────────────╯│
│ Your life ahead                     Add  │
│ ● ╭ Employee              now to 51 › ─╮ │
│ │ ╰────────────────────────────────────╯ │
│ ● ╭ Bridge                51 to 67 › ──╮ │
│   ╰────────────────────────────────────╯ │
│ What your plan says                      │
│ ╭ 🛍️ 4.450 € ───────╮╭ ⛵ 65 ───────────╮│
│ ╰───────────────────╯╰──────────────────╯│
│  ╭ 9 months later        [Undo] [Keep] ╮ │
└──────────────────────────────────────────┘
```

On the Mac and iPad: the header row; your last Monday with the chart, what's tried and *Your life ahead* on the left, *Try a change* as a panel beside them, or between the two when the page is too narrow; then *What your plan says* across the page. Tiles in white do something, tiles in color say a number.

- **Your last Monday.** A card: "Your last Monday" ("Your last Monday, with this" while something is tried, with a chip for how far that moves it: "9 months later", "Same date"), the date and your age then, large ("February 13, 2040, at 51"; "You could stop today", or "No date works yet"), the date it was, and how sure: "In 9 of 10 futures your money lasts to 95." It's always the earliest day you could stop. The date dims while it's being worked out again. Before the first calculation it's the answer recorded at the last check-in. A calculation's progress shows under it ([Calculating](#calculating)). Then the chart (below).
  - **Your pick.** When the plan stops at an age you picked, saved or being tried, a row over the chart says that day and how sure it is: "Your pick: April 13, 2037, at 49" over "Works in 5 of 10 futures". It opens [the day you pick](#stop-on-a-day-you-pick). It stands next to your last Monday and never takes its place. Today has the row too, under your date.
  - What stops the plan from answering (it can't run, a change wasn't saved) shows above it as a banner, with *Try Again* after a failed run; what it assumed that you may want to change shows under it, quietly, a line each with the way to fix it: "TFR counts as cash: it has no mix of investments set. *Set one…*", which opens the account (two at most; the rest with the inputs they concern).
  - **Feedback screenshots** hide the date, the age, the futures and the values of what's tried; amounts are amounts.
- **The chart** (`DecadesChart`): your records to now, then the plan's futures to its end, across your ages. Its legend, one row: *Typical* (the median, a blue line), *Half of futures* (the 25–75% band) and *8 in 10* (the 10–90% band), and, while something is tried, *With this* in place of *Typical* and *As it is*, the plan as it is, dashed. Above the chart on iPhone, beside the title on the Mac and iPad.
  - Your money to now in ink, then the futures from now: the typical one as a blue line, half of them in the darker band and 8 in 10 in the lighter one. The value axis fits the past and the typical future, its top about a tenth above the higher of them, so the typical line stays readable however far the luckiest futures grow; the bands may run off the top, cut at the edge. The gridlines' amounts are at the left (multiples of today's value while amounts are hidden).
  - A rule at *Now* ("Now, 38"), and one at the day you stop, with your last Monday and your age then in a blue label ("27 Mar 2051, at 63"; with a change that's tried, the day the page says, also while the runs are still coming in), and a dashed orange one at an age you picked ("Pick, 49"), where the futures drawn stop then.
  - Your ages along the bottom (every 1, 2, 5, 10 or 20 years, as many as fit; years without a birth date), and the plan's chapters as a band under them, each in its colour and named where its name fits.
  - The past reaches back as far as the accounts' time span (*History* in the accounts list's chart).
  - **The past is in the plan's money.** The futures are in today's money (the money of the latest check-in), so the past is too: each month turned with the base currency's inflation index, as the accounts list's chart in *Today's EUR*. When the index misses a month shown, the whole past is as recorded instead, with a note ("Your past is as recorded, not in today's money like the futures: Mar – May 2024 have no inflation values yet.") and *Fill In Past Prices…*. Without any inflation values, the past is as recorded.
  - **The past shows the money in the plan.** The projection is of what the plan counts (e.g. without your home and its mortgage), so the past covers the same accounts, through the latest check-in, where the plan starts, and its total meets the projection's median there. The alternatives mislead: net worth up to today and then a projection of less would look like a fall at today, and carrying the home on at its last value would invent a forecast the plan doesn't make.
  - **Reading it.** The pointer, or a finger touched and held then dragged, reads the money there: a rule, a dot and a callout with the date and your age, then your value, or over the futures the median as the headline with *Top 10%* and *Bottom 10%*. The callout's amounts are short: below 1.000.000 in full (`300.000 €`), from there in millions with three significant digits (`1,00M €`, `12,3M €`), and from 1.000.000.000 in billions the same way (`1,00B €`). VoiceOver reads the chart with its audio graph and chart details, and the full amounts.
  - **Old prices.** When a value in the chart uses a price more than 31 days older than its date, a note under it says so: "10 values in the chart use a price more than 31 days older than their date (Gold coins)." with *Fill In Past Prices…* (see [Instruments](#accounts)).
  - **Partial totals.** Where a total misses something (a price or an exchange rate, or an account with no value yet), the line is dashed and grey there, and a note under the chart says what and when, with *Fill In Past Prices…* when some of it is prices or rates.
  - While something is tried, the chart is the plan's with it, and the plan as it is shows as a dashed line in the taxes' colour.
- **With this change.** Every sheet that changes the plan (work, a pension, other income, a contribution, an event, spending, the target mix) has, after its form, *With this change*: your last Monday with the change, large, with a chip for how far it moves it ("10 months sooner", "A year later", "Same date") and "Was 27 March 2051, at 63.", and with an age set "Stopping on 18 April 2050, at 62: 8 in 10."; the plan's chart with the change, the plan as it is dashed under it (*As it is*); and four small tiles, each with how it moved in a capsule, green when it's good news, orange when not: **How sure** ("9 in 10", "▲ from 8 in 10", against the plan as it is at the same age), **Saved a month** (while working), **You could spend** (a month, retired) and **Money left at the end** ("at 95, typically"). It's worked out as you type: what the engine kept for the copy shows at once, else, once the form rests for 250 ms, a quick estimate, then every run; meanwhile the last figures dim (before any, the plan as it is dims, with "Working out what it does…"). Before a change it shows the plan as it is, so the chart is there when you start typing: its date with "Change something above to see what it does to your date.", its chart (*Typical*) and its tiles, without capsules. The sheet's confirm button reads *Apply*, and *Save as a New Plan…* under the preview saves the plan with the change as another plan instead (with Plus). The preview's runs are the sheet's own: they don't replace the plan's results or show a calculation's progress, and the engine keeps them like any run, so applying the change shows its results at once.

### Your life ahead

*Your life ahead* shows the saved plan's chapters in order, and its sheets change that plan, whatever is being tried. *Add* has a cost or income to try, and a work phase, a pension, other income, a contribution, an event, a later phase of spending or a change of mix, each in the chapter it starts in.

- **A chapter** has a dot in the colour of its kind of life (grey while working or between jobs, orange for the bridge before the pensions, violet with them, a lighter violet for a later phase of spending), its name ("Employee", "Not working", "Bridge", "Retired" when no pension is ever paid, "Pension" or "Pensions", "Slowing down" or "Spending more" for a later phase), its ages ("now to 41", "41 to 55", "67 on"), its month's money in words ("4.200 € take-home, 3.000 € spent, 1.200 € saved a month", "3.000 € a month from your savings", "1.900 € from pensions, 1.100 € from savings") and its one-offs ("New car 2031, 25.000 €"). While the plan stops as early as it can, the first retired chapter starts at your age on the day you stop, which can be a year less than the earliest age. On iPhone a chapter is a card, with a line down the left through the dots; on the Mac and iPad the chapters are rows on one card. It opens the chapter's sheet (below).
- **What's being tried** that starts in a year, such as a year off or a cost, stands after the chapter it falls in, with a dot in the accent and "being tried".
- **A chapter's sheet**, titled with its name and "41 to 55, 2029 to 2043", with *Done*. The chosen chapter follows its first year, so the sheet stays put while an edit moves the chapters. Each value has one place where it changes. First its settings, then its words:
  - **In this chapter** ("A month, in today's EUR"): every input that starts in the chapter, once, as a row with its name and its value, each on one line, and a chevron: when work stops ("As early as you can"), spending while working or in retirement and flexible spending ("Never below 80%", "Off"), a later phase of spending ("Spending from 75"), take-home pay, pensions, other income, contributions ("Into Fondo pensione", or a one-off's amount), events ("2031, −25.000 €"), the target mix and its changes with age ("Your savings from 60", "60% in shares") and the plan's end in the last chapter; "Nothing starts in this chapter." without any. VoiceOver adds each row's details ("At 54, in 2042", "From 67, after tax"). When work stops and the plan's end open their small editor (a popover pointing at the row on the Mac and iPad, a sheet on iPhone): its stepper or switch, applied as you change it. Spending (while working, in retirement, flexible, and each later phase) and an item open a sheet, the target mix its own. A sheet has a grouped form with an inline title, then *With this change*, and *Cancel* and *Apply*: it edits a copy, which *Apply* writes into the plan, and while it has changes, swiping it down does nothing. An input's problems show on its row. Under the rows, what carries on from earlier chapters ("Continuing: Spending while working · Saving into Fondo pensione · Target mix"), and **Add to This Chapter**: before retirement, a work phase (from the chapter's first day) or a contribution (in a later chapter, a one-off in its first year); in retirement, a pension from the chapter's first age or a later spending phase from its middle; in any, other income (from when work stops in the chapter it stops in, else from the chapter's first age) and an event in its first year. Each opens its sheet, titled for a new one ("New later spending"), and adds nothing until *Apply*.
  - **What happens**, on a card, in words that only read, their values in bold: "You take home **4.500 €** a month and spend **3.000 €**, so you save about 1.500 €.", "You stop working **as early as you can**, at 54 in 2042, and spend **3.000 €** a month, all from your savings.", "**State pension** pays **1.100 €** a month from **67**.", "In **2031** you spend **25.000 €** on **New car**." Amounts are a month's, from the plan's yearly ones, in today's money. An uncertain windfall says what it's worth to the answer: "At **62** you may receive **150.000 €** from **Inheritance**, **80%** likely; without it, your earliest age would be 56." ([PLANNER.md](PLANNER.md#ages-without)).
  - Under the words, a month's money as a bar, with a line under it: while working, "Spent 3.000 €" and "Saved 1.500 €", or, when pay falls short, what your savings add; retired, what comes from your savings and, once calculated, the tax on what's sold, as the chapter's average a month in the median run ("400 € of it tax, on average"; from its first whole year of retirement to its last, the years the run reaches, a year without tax counting as none). An average, not the first year's: the share of gain in what's sold grows over the years, as what was paid for what's left shrinks with each sale and with inflation while its value keeps its returns, so the first year pays the least. With pensions or other income, what they pay ("Pensions", "Other income", or "Income" for both) and what's left to draw or to spare.
  - **Along the way, typically**: the milestones the median future reaches in the chapter, as rows, the name and when ("400.000 €", "mid 2027"), four at most, then "And 2 more ahead." ([Milestones](#milestones)).
  - **What can go wrong**, once calculated: in the bridge, "In 3 in 100 futures, the money you can draw runs out before Fondo pensione opens at 67."; in a chapter where futures run out, "Most of the futures that run out here do so before 85."
- **The age they're cut at.** Work stops at the plan's own age, else the earliest age the plan found, else the one recorded at the last check-in. A plan asking for the earliest age with none of these yet assumes 65 until it's calculated, and says so where work stops.
- **Outside the plan's years.** Inputs that apply in no year the plan runs (an event after its end, a work phase over before it starts, a pension without an age) are listed after the chapters as settings, like the rest. Without a birth date there are no chapters: a card asks for it instead.
- **What every chapter shares** is in the plan menu: *Assumptions…* opens a sheet of collapsible cards with a one-line summary each: **You** (the birth date, as in Settings), **Taxes**, **Assumptions** (inflation, shares above inflation, the tax on investments), **Target mix** and **Simulation**; *Target Mix…* and *Flexible Spending…* open their own sheets. The disclaimer ends the page.
- **Problems** are worded for the screen: accounts by their names, not their IDs ("A contribution goes into Fondo pensione, which the plan doesn't count; it's left out.").

### Try a change

Six things that would change the date. On iPhone each is a white tile that opens a sheet. On the Mac and iPad they're a panel: the levers and the ideas are on it, with *See What Stopping Sooner Takes…* between them, *Stocks and cash* and *How sure it has to be* open in a popover, and the rest in a sheet.

Everything tried adds up, also with a budget tried on Budget, and nothing is saved until *Keep* ([Undo and Keep](#undo-and-keep)). Your last Monday, the chart and the numbers show the plan with it: your date after a moment, the chart once the plan has run, first with fewer runs, then with all. Under your last Monday each change tried has a row, with a button that takes that one back. A budget's row stands for the spending in retirement that goes with it.

#### Stop on a day you pick

"As early as you can" until you pick an age, then "Stop at 49", with how far that birthday is from the plan's day: "April 13, 2037, 2.8 years sooner than planned". Then what stopping then takes, each enough on its own ([PLANNER.md](PLANNER.md#picking-a-day)): spend less for good, bring in more until then, have this much more today, or change nothing, with how many of 100 futures work. When the age works already it says how much more you could spend. *Stop as Early as You Can* goes back.

Under it, **If you stopped at another age**: "How many of 10 futures keep your money lasting to 95, stopping on that birthday.", a bar for each of up to 11 ages around the earliest age, as tall as the futures it lasts in, the earliest age's in the accent and the age picked outlined, a dotted rule at your confidence level, the ages under them, and the answer in words ("As you turn 63: 9 in 10. As you turn 60: 6 in 10."). Tapping a bar picks that age, and the earliest one goes back to stopping as early as you can. It comes with [Plus](#plus).

#### Earn or spend differently

The levers (`PlanLevers`), each with its value over its slider and, once it's moved, what the plan says: **Stop working at** ("As planned: as early as you can"), **Take-home pay, until you stop** ("As planned: 6.833 €"; with pay in more than one phase, what moving it does to each: "In each working chapter: 4.500 €, then 3.800 €") and **Spending, in retirement**. Pay and spending move 50 a month at a time. Without pay it says "Set take-home pay in a working chapter to move it." They come with [Plus](#plus): without it they rest at the plan's values, with *Move the Levers…*.

#### Try an idea

Six things many people wonder about: a four-day week, another child, a year off, renting out a room, a better-paid job, an inheritance ([PLANNER.md](PLANNER.md#ideas)). Each says what it changes ("from 2028, 20% less pay") and the month you could stop with it alone, with how far that is from the plan's ("3.2 years later"). The dates come one after the other, a second or so each. One the plan can't run with says "Can't be worked out". Tapping one tries it, outlined, and tapping it again takes it out. One the plan has already says "In your plan. See it without." One that doesn't fit isn't there: pay without work to come, or another child after 50. They come with [Plus](#plus).

#### Add a cost or income

One thing you'll pay for or get: *Cost* or *Income*, a name with an emoji (six to pick from for each), *Once* or *Every Month*, how much, from when, with your age then, and for something monthly until when ("The plan's end" at the slider's right). The plan tries it from the moment the sheet opens, or, while another plan's change is being tried, from the first touch, as that ends the other. Closing the sheet without having touched it takes it back out. *Keep* puts it into the plan: a cost once as an event, a monthly one as a spending line on top of the budgets, an income as an event or other income. It keeps its emoji, and the chapters show it. It's in *Your life ahead*'s *Add* menu too, as *Cost or Income…*.

#### Stocks and cash

What you hold until you stop, and after ([PLANNER.md](PLANNER.md#shares-until-you-stop-and-after)). Each has its mix as blocks side by side, a slider for the stocks, about how much it grows a year and how bad a bad year is. The rest keeps its proportions. Under them is what to move today: "You hold 81% in stocks today. Move 1.500 € out of stocks to match." *Change Each Kind of Asset…* opens the target mix, which is the saved plan's, so it waits while another mix is tried. *Mix* over [what you hold](#accounts) opens this too.

#### How sure it has to be

"In 90 of 100 futures your money lasts to 95.", with the hundred futures as cells, those that work first. Under them, the age around which the money runs out in the others.

- **It has to work in** is the plan's confidence level, a slider from 60 to 98 of 100. "Ask for more and you work longer."
- **Spend 10% less after bad years** turns on [flexible spending](#the-editors), and says your last Monday with it.

### Undo and Keep

What's tried ends in one way everywhere: a bar over the bottom of the page or the sheet, with what it does to your last Monday on the left, and *Undo* and *Keep*.

- **What it says:** how far the date moves and the new date ("9 months later", "November 12, 2040, at 52"); for a day you pick, that day and how sure it is ("April 13, 2037, at 49", "Works in 5 of 10 futures"); or why the plan can't run. Over Budget it counts in Mondays ("12 Mondays sooner").
- **Undo** forgets everything tried. **Keep** saves it into the plan, and closes the sheet it's in. Holding *Keep* (the arrow beside it on the Mac) offers *Keep as a New Plan…*, which asks for a name and leaves this plan as it was; it comes with [Plus](#plus).
- One plan is tried at a time. What's tried stays while you move between pages, and is forgotten when the app closes. When the plan is changed elsewhere, on another device for example, it moves onto the new plan. It ends, and the bar says so, when something it changed is gone.

### What your plan says

Once there are results, four numbers on colored tiles, with what's tried in them. A tap says what a number depends on, in a popover on the Mac and iPad and a sheet on iPhone. In today's money, in the library's base currency; the rest is in *Export Calculations…*.

- **🛍️ Spending you can afford** ("4.450 €", "a month, in 9 of 10 futures"): the highest spending in retirement that still meets your confidence level. It says how that compares with what the plan spends ("so 321 € a month is spare") and what you could spend if it had to work in 8 or 5 of 10 futures, from quick runs. *Try spending 4.450 €* tries it.
- **⛵ If you stopped saving now** ("65", "is when you could stop"): the age you could still stop at if you saved nothing more ([PLANNER.md](PLANNER.md#ages-without)), beside stopping as planned and at your pace of the last 12 months.
- **🧮 Needed to stop today** ("1.852.000 €", "you have 21%"; [PLANNER.md](PLANNER.md#assets-needed-to-retire-today)): how much of it you have, and when you typically get to the next shares of it.
- **🏁 Money left at the end** ("typically, at 95"): how bad and good futures end, how many run out first, and the taxes from now to the end.

### Changing the plan

#### The editors

- **New plans and items.** A new plan retires as early as possible, and takes its tax rates and spending from the main plan (else another plan), since you've said them already. A library without plans starts from 30.000 euros' worth of spending in its base currency at its latest exchange rate, to two significant figures (35.000 for dollars, 4.800.000 for yen), or 30.000 when it has no rate to the euro, and with no tax rate on investments: it runs as if they weren't taxed, with a notice to set the rate. A new work phase earns 4/3 of the plan's spending while working, a new contribution is a thirtieth of it a year and a new event an expense of a third, so every default is in the plan's own money; a new pension starts at 67, with its amount to enter.
- **Amounts a month.** The settings, the small editors and the sheets take amounts a month, as the words say them (the plan stores them a year: a month typed in counts twelve times). One-offs, events and the wealth tax's allowance are their amount.
- **Work phases.** Each is a setting in the chapter it starts in ("Employee", "2026–28 · take-home pay · grows 1% a year", "3.333 €"). The editor has the name, the dates (from, and until a date or retirement), **Take-home pay** a month, as it has grown to this year ([PLANNER.md](PLANNER.md#work-pensions-and-other-income)), and an optional real growth: "What reaches your bank account in a month, after income tax and social contributions, in today's EUR. Growth is a year, above inflation."
- **Pensions.** Each is a setting ("State pension", "From 67, after tax", "1.167 €"). The editor has the name, the age it's paid from, and **After tax, a month**: "From your pension statement, after the tax you expect to pay on it, in today's EUR."
- **Other income.** Each is a setting ("Rent", "From 45 until 85, after tax", "800 €"), and in the chapter's words: "Part-time pays 1.500 € a month from when you stop working until 60." The editor has the name, **From when you stop working** (on) or the age it starts at, **Stops at an age** and the age, and **After tax, a month**: "Rent, a side business, an annuity, or part-time work once you stop your main job, after tax, in today's EUR. Unlike work, it doesn't stop when you retire."
- **Contributions.** Each is a setting ("Into Fondo pensione", "Until you stop working", "417 €"). The editor picks the account it goes into ("Paid into the account, and drawn once it's available (Available from age on the account). The rest of your savings goes to the money you can draw."), and whether it's paid every month (**A month**, until retirement or a date) or once, in a year. Then **Paid on top of your pay**, off for a new one: "On for money that never reaches your bank account, such as what your employer pays into a pension. Off, it comes out of your take-home pay." ([PLANNER.md](PLANNER.md#work-pensions-and-other-income)).
- **Spending.** While working (in the first chapter), in retirement (where you retire), and the later phases (from an age, a share of it, where each begins). Each is a setting with a sheet of its own:
  - **Spending while working:** **A month**: "In today's EUR.", then what the cash and savings accounts recorded going out a month in the last year, when they did: loan, mortgage and credit card payments included, money moved between your own accounts left out.
  - **Spending in retirement:** **A month**: "In today's EUR. Later phases spend a share of it."
  - **Later spending:** the age it starts at (**From 75**) and **Share of spending**, each a row: "From an age, a share of what you spend in retirement." **Delete** at the bottom removes a phase already in the plan.
  - **Flexible spending** ([PLANNER.md](PLANNER.md#flexible-spending)), a setting after spending in retirement:

  ```
  Flexible spending                      [ ● ]
  Cuts spending in retirement after bad years and restores it after good ones, as real
  retirees do, instead of spending the same whatever the markets do. A future only fails
  if you'd have to spend less than the floor.

  Cut by                                [10] %
  Never below                           [80] %
  Of the plan's spending in retirement: 28.800 €/yr.

  GUARDRAILS
  Cut when it rises by                  [20] %
  Restore when it falls by              [20] %
  Each year the plan compares the share of your money you draw with the first year of
  retirement's: this much above it, spending is cut; this much below it, a cut is restored.
  ```

  - The switch writes `{ "enabled": true }`; turning it off keeps settings that differ from the defaults (`enabled: false`), and with only defaults removes the rule, so nothing is written.
  - The fields show the defaults as their prompts; a field left empty, or set to its default, isn't written. *Never below* is also shown in money: the floor share of the retirement spending, before the phases, hidden with the eye.
  - The guardrails are a section of their own, with their explanation under them. Settings out of range show as errors above the chapters.
- **Taxes** ([PLANNER.md](PLANNER.md#the-model-in-brief)):

  ```
  Tax on investments                    [26] %
  Paid on the gain part of what you sell and, every year, on the income your
  investments pay out (Assumptions, income yield). 26% in Italy, for example; 0% if
  they aren't taxed. Income from work, pensions and other income is entered after tax.
  ──────────────────────────────────────────
  Wealth tax                             [ ● ]
  Rate                                [0.2] %/yr
  Untaxed allowance                  [5000] EUR
  A yearly tax on the money you can draw, above the allowance. Accounts available only
  from a later age, such as a pension fund, aren't counted until then.
  ```

  - Until the rate on investments is set, the plan runs as if investments weren't taxed: the card and the answer show the warning "Tax on investments isn't set, so the answer assumes none. Set it under Taxes (0% if they aren't taxed).", and the summary says "Tax on investments not set".
  - Turning the wealth tax off removes its rate and allowance from the plan.
- **Assumptions.** Inflation, then each class's real return as its mean and its median, and its volatility, three fields a row ("Crypto 16.6 % · 0 % · 70 %"). Either return can be typed: the other follows from it and the volatility, and changing the volatility keeps the one that was given (crypto's default is given by its median). The line under them: "Placeholders to review, not forecasts: real returns after fund costs. The mean is the average year, the median the typical one, which a portfolio rebalanced every year grows at. Enter either: the other follows from the volatility." What equals the default isn't written to the plan. The card's summary shows equity's return as it's given: "Equity 5% typical year", or "Equity 4,5% average". Then an optional **income yield** for equity and bonds: "The part of the return paid out as income each year (dividends, interest), taxed every year at the rate on investments. Leave it empty to count it as growth, taxed when sold." Then the estimate of unrealised gains for holdings without a purchase cost, and the accounts in the plan, each with a switch. A class the portfolio holds whose median is below −2% a year gets a warning on the card: "Crypto's returns give a typical year of −18% (an average of 0.0% at 70% volatility): holding it and rebalancing back into it every year shrinks your portfolio. Check its return under Assumptions."
- **Target mix.** A sheet of its own, opened from the chapters' words and from its card in *Assumptions…*: the mix the plan rebalances the money you can draw to every year ([PLANNER.md](PLANNER.md#target-mix)). It's a grouped form like the work phase sheet, and like it edits a copy of the plan's target mix and its changes with age: *Apply* writes them to the plan, *Cancel* throws them away. Once something is changed, swiping the sheet down does nothing, so only *Cancel* loses an edit. The footer of its first section says what rebalancing does: "Each year the plan rebalances the money you can draw back to this mix: what you save goes in at it, withdrawals sell every class alike, and rebalancing isn't taxed."

  ```
  Cancel            Target mix          Done

  REBALANCE TO
  ┌─────────────────────────────────────────┐
  │ [ Today's mix | A mix I choose ]        │
  └─────────────────────────────────────────┘
  Each year the plan rebalances the money you can draw back to this mix: …

  TARGET MIX
  ┌─────────────────────────────────────────┐
  │ Equity                         [80] %   │
  │ Today 46% · 44% of all                  │
  │ Median 5.0% a year                      │
  │ Bonds                          [20] %   │
  │ Today 0% · 5% of all                    │
  │ Median 1.5% a year                      │
  │ Crypto                         [  ] %   │
  │ Today 35% · 28% of all                  │
  │ Median 0.0% a year                      │
  │ ✓ Total 100%                            │
  └─────────────────────────────────────────┘
  Grows at a median of 4.5% a year, rebalanced every year (today's mix: 3.0%).
  Today: the share of the money you can draw, then of all the money in the plan.

  FROM RETIREMENT                         ⊖
  ┌─────────────────────────────────────────┐
  │ [ At an age | At retirement ]           │
  │ The year you stop working, whatever age │
  │ the plan finds: 55 in this plan.        │
  │ Equity                         [60] %   │
  │ Bonds                          [40] %   │
  │ ✓ Total 100%                            │
  └─────────────────────────────────────────┘
  Grows at a median of 3.6% a year, rebalanced every year.

  FROM 75                                 ⊖
  ┌─────────────────────────────────────────┐
  │ [ At an age | At retirement ]           │
  │ From 75                          [–|+]  │
  │ …                                       │
  └─────────────────────────────────────────┘

  ┌─────────────────────────────────────────┐
  │ + Add a change with age                 │
  └─────────────────────────────────────────┘
  Accounts available only from a later age, such as a pension fund, keep their own mix until then.
  ```

  - **Rebalance to: today's mix or a mix I choose.** *Today's mix* writes nothing (no `targetMix`): the money you can draw is rebalanced back to its own mix today, crypto included; the section's footer says so, with how that mix grows. *A mix I choose* starts from today's mix of the money you can draw in whole percentages, to edit; going back to *Today's mix* removes the mix and its changes with age.
  - **Per asset class** (equity, bonds, cash, gold, crypto, real estate, and any other class held today or named in the plan), a row of the *Target mix* section (*Today's mix* with today's mix): its name, with two lines under it: *Today*, its share of the money you can draw and of all the money in the plan ("Today 46% · 44% of all"), and its median real return from the assumptions ("Median 5.0% a year"), so what a class like crypto does to the mix is in view. With *A mix I choose*, the row ends with its target, a percentage typed as you go (an empty field or 0 leaves the class out). The fields have one width in every section, growing with the text size, so they line up. The footer says what *Today* counts.
  - **The total** is the section's last row: "✓ Total 100%", or an error line until it is ("Total 95%. Adds up to 95%: add 5% to reach 100%."); a plan saved short of 100% runs scaled, with a warning on the *Assumptions…* card. The footer has the mix's median growth, rebalanced every year, against today's mix's. A plan with changes with age but no mix from today says instead that each account keeps its own mix until the first change.
  - **Changes with age.** A section per change, after the target mix: its title as the header ("From retirement", "From 75") with a button that removes it; then *At an age* (a stepper kept after today's age and between the changes before and after it) or *At retirement* ("The year you stop working, whatever age the plan finds"), its own percentages and total, and its growth in the footer. *Add a change with age*, in a section of its own, adds one from retirement first, then ten years after the last, starting from the mix before it; its footer gives an example while there are none, and says that accounts available only from a later age keep their own mix. A change whose age has passed says "You're 56: this already applies from the start." with **Make it the target mix**, which makes it the target from today so every version reads the plan the same.
  - **VoiceOver** reads each class as its name, today's shares in words ("Equity today: 46% of the money you can draw, 44% of all the money in the plan"), its median ("Equity median return 5.0% a year") and its target field ("Equity target, percent"); each change's title is a heading, and its fields read as "Equity, From 75, percent".
  - **The *Assumptions…* card** shows the mix in words, the target ("Rebalance to") and a line per change ("From 75" with "Equity 40% · bonds 60%"), with *Edit Target Mix…*, which opens the sheet. Issues about the target mix (a total, ages that don't go up, a change after the plan's end) show on this card; the summary reads "Today's mix", or "Equity 80% · bonds 20% · changes at retirement and 75".
- **Simulation.** The number of runs, the confidence a "yes" needs, and the random seed.
- **Validation.** Issues appear on the row of the work phase, pension, contribution or event they're about, on the *Assumptions…* card they concern, and the rest (spending's, and those about a whole list) above the chapters:
  - ⚠︎ for warnings, e.g. "State pension starts after the plan's end age, so the plan never pays it.";
  - ⛔︎ for errors that stop the plan from running, e.g. "Employee: enter the income after tax for this phase (netIncome)."

### Compare Plans

Each plan with your last Monday, how much sooner or later than the main plan's it is, who pays for your life with it as a strip (stopping at the age it has set, if it has one), and one line on its money: "2.500 € saved a month until you stop, then 4.167 € spent." A tap opens the plan. *Use This Plan* makes it the main one, and *Copy Base case* starts another. It opens from the plan's menu, and from *Plans* in the sidebar once there are two.

### Export Calculations

When an answer looks wrong ("I need 2 million to withdraw 20,000 a year?"), *Export Calculations…* in the plan picker's menu (iPhone, iPad and Mac) and in the Mac's Plan menu writes every calculation behind it as Markdown ([PLANNER.md](PLANNER.md#calculations)), for the plan on screen (with the levers where they are, once one has moved), to check it or give to someone else. It's a small sheet:

```
┌──────────────────────────────────────────┐
│            Export Calculations     Done  │
│ Anonymize                          [ ● ] │
│ Round amounts to       The nearest 100 ▾ │
│ Leaves out names, account and plan names │
│ and exact dates, and rounds amounts, so  │
│ the file can be given to someone else.   │
│ ⇪ Share Plan calculations.md…            │
│ ⇩ Save Plan calculations.md…             │
│ Markdown: the plan as read, the starting │
│ portfolio, the chance of success by      │
│ retirement age, the expected and median  │
│ runs year by year, and why runs fail.    │
└──────────────────────────────────────────┘
```

- **Anonymize** is on by default, with the rounding: whole amounts, or the nearest 100, 1,000 or 10,000.
- The plan runs in full off the main thread while the sheet shows "Calculating…", and again whenever an option changes; then **Share…** hands the file to the share sheet (Save to Files on iPhone), and on the Mac **Save…** opens a save panel. A plan that can't run says why.
- The file, *Plan calculations.md* anonymized or *Base case calculations.md* (the plan's name) otherwise, is written to a temporary folder. While amounts are hidden, the file still holds them.

## Import (Mac first)

A page in the sidebar on the Mac and iPad, a sheet on iPhone, with its steps along the top, as described in [IMPORT.md](IMPORT.md):

- **Mac and iPad:** the title is "Import", and the Mac window's subtitle says what's open ("3 statements", or the file's name). The steps are a capsule in the middle of the toolbar: each step's number in a circle and its name, the current one on a raised white chip, a done one with a check. Done isn't one of them. *Add Files…* is at the toolbar's trailing edge on the first step. A bar at the bottom says why Continue waits, at its leading edge in the warning color with a warning sign ("Choose the account of export (3).csv to continue."); then *Cancel* on the first step, which starts over (a sheet closes), or *Back* on the others, and *Continue* (*Import* on Review). Done has neither the steps nor the bar.
- **iPhone:** the navigation bar has *Cancel* on the first step (*‹ Files* back to the step before on the others), "Step 1 of 3" and *Next*, which is dimmed while the step waits; under it the step's name as a large title. Review imports with a button across the bottom.

1. **File.** A drop zone, or the result of dragging a file onto the app. Bank statements are listed as in *Files* below.
2. **Format.** The detected settings, each a picker with a live sample: encoding, delimiter, header row, decimal and thousands separators, date format, and whether empty cells are skipped.
3. **Columns.** A table: the column header, sample values, *Imports as* (Balance of…, Quantity of…, Price of…, Ignore), and a per-column format override. The layout: a row per date, per record, per trade, or a bank statement.
4. **Accounts.** Names in the file matched to accounts (existing, new, or ignored), plus proposed closings, which are off until you turn them on.
5. **Preview.** The parsed grid with errors highlighted, counts (new, updated, identical, conflicting), and the conflict policy.
6. **Done.** A summary, **Undo import**, and **Save as profile**. When the import created instruments that have no price source (a broker's export gives an ISIN and a ticker, never a source), a **Price sources** section lists them with **Find Price Sources…**: a sheet searches Yahoo Finance for each one in turn by its ISIN, else its ticker, else its name, and chooses the first listing in its currency, as *Find…* in the instrument editor does ([Accounts](#accounts)). Each can take another listing, none, or another search; *Save* sets the chosen ones in one edit. When the import's positions are valued on dates without a price, a **Past prices** section lists them ("12 past values have no price for XAU") with **Fill In Past Prices…** ([Adding history](#adding-history)). Then the answer after an import, below.

**After an import.** Done (a section, or a card on bank statements' page) offers what an import changes about the answer, unless the import was opened from a check-in, which records the answer itself:

- **Your round amounts.** While first launch's starting estimates are open and the import brought in real accounts that can stand for them (current and savings accounts for cash, investment accounts for investments, pension funds and TFR for the pension, property for the home, a mortgage for the mortgage; `Library.accountsReplacing(_:)`), each is listed, ticked, with what replaces it ("Replaced by Conto Fineco and Directa"). *Replace Estimates* replaces the ticked ones in one edit with a backup labeled `replace-estimates`: an estimate is closed the day before the real values start, with the first of them as its successor so charts continue, or removed when the real values reach back to its day (`Library.replacement(of:)`). Then the main plan runs, and *Undo Import* is no longer offered: undoing would leave the replacement behind, and both edits have backups in *Files & backups*.
- **What your file says.** While the plan still has the pay and spending first launch asked for, on the device it was set up on (`AppPreferences.guessedMonth`), and the bank's lines say something else (by more than a twentieth): "You said you spend about 4.300 € a month. Your file says 3.940 €, in a typical month of 6." and the same for take-home pay. The typical month is the middle one of the file's whole months, a year at most (Tracker's `Valuator.typicalMonth(in:)`). *Use them in your plan* is on, and *Use These Numbers* puts them into the plan, to the ten, replaces the estimates ticked, and works the answer out again. Spending once you stop follows unless it was set apart.
- **Your answer.** The first import into a library with a main plan and no recorded answer runs the plan on its own, as first launch does, unless estimates wait to be replaced. Either way the run records the answer for the latest check-in date and shows it here, with its progress, then as "Your last Monday could be 14 May 2052" over "At 58, in 9 of 10 futures.", with how it moved from the first sketch ("2 years sooner than your first sketch."), and *Open Plan*.

A broker's transactions (Directa's or Fineco's movements, Degiro's or IBKR's exports) are recognised when the file is read and imported as trades, *A row per trade* ([IMPORT.md](IMPORT.md#broker-transactions)):

- **Format**'s note on empty cells says what they do to trades: each row is still a trade, recorded without the value; read as zero, an amount (net or gross) is 0, and a quantity, price, fee, tax or ratio is still left out, since 0 is no value for them.
- **Columns** offers the trade's fields (Date, Trade type, Instrument, Quantity, Price, Currency, Amount (net), Gross amount, Fees, Tax, Split ratio, Note) and *Account of every row* when the file has no account column. An amount column's format says how its signs are read.
- **Types**, between Columns and Accounts: each word the file uses for a transaction ("Acquisto", "Ritenuta su dividendo", "Giroconto") with its number of rows, where its type comes from (the usual word, set by you or the profile), and a picker of trade types, or *Leave out*. A word the importer doesn't know shows a warning and its rows are left out until you choose; nothing is guessed. Below, how amounts are signed (automatic, without signs: from the type, signed: as written) and notes on how the file's signs were read.
- **Accounts** proposes making an account record trades when the file has trades for one that doesn't, with what that changes. It's off until you turn it on; while off, its trades are left out. Or choose another account.
- **Preview** shows the trades like other records ("Directa, buy, 12 Jan 2026 · Buy 15 VWCE at 102,30 · −1.539,50 € · fees 5 €"), with how many of the records are trades; **Done** counts them, names the accounts now recording trades, and has **Undo import** as always.

A bank's statement of a current or savings account is recognized when the file is read and imported as the account's money in and out, *A bank statement* ([IMPORT.md](IMPORT.md#bank-statements)). Every statement opens as a list of files, one or many, so more can be added. Its steps are Files and Review, then Done, with Accounts between them only when the import proposes opening the account earlier or closing it. The import doesn't ask what lines are: it writes them with what its rules, the senders and the words suggest, to be checked on each month's lines whenever you like ([A month's lines](#a-months-lines)):

- **Files** lists the statements, the same for one file or many:
  - **Mac and iPad:** "Your statements", under it what it's for ("Every account's CSV at once: a month's or ten years' worth. Each file's account is found for you."), and at the right *These files are* with *Bank Statements | Brokerage Transactions*. Then a table, a line per file: *File* (an icon, the name, and under it the bank and the lines read, "DKB · 311 lines", or "Bank not known · 58 lines"), *Covers* (the months it's read as covering, "Jan – Dec 2025", or its days when it starts or ends on a day of its own), *Balance* ("Adds up" with a check, "Doesn't add up on 3 days" in the warning color, or "No balance column") and *Account* (a menu of the cash and savings accounts that don't record trades, and under it how it was found: "Its balance follows on from 31 Dec 2024", "Remembered from last time" or "Named in the file"). A file nothing recognized is tinted, its menu reads *Choose…* in an orange ring, and under it "Which account is this a statement of?" in the warning color. Files that can't be read are lines with why. Under the table, a zone to drop more statements; dropping or *Add Files…* adds them to those listed, which keep their accounts and answers. Then *Between these files*, with two files or more: how many transfers were found in both files and paired, with *Show* listing each one's day, accounts and amount; and "No gaps or overlaps: each file's closing balance is the next one's opening balance.", or the days an account's files leave out or cover twice, in the warning color.
  - **iPhone:** *Bank Statements | Brokerage* across the width, then "3 statements": each file's name, wrapping when it's long, with its account, or *Choose Account ›* in the warning color, a menu of the accounts; under it what it covers and how its account was found ("Jan – Sep 2025 · remembered from last time"), or for a bank that isn't known "bank not known · 58 lines" and *How It's Read…*. Under them "Which account is export (3).csv a statement of?" while one waits, a row *Add Files…*, and *Between these files* in short: "14 transfers paired", "No gaps or overlaps".
  - A file's bank is the name of the saved profile it's read with, up to its first comma ("Fineco, movimenti" is Fineco), else its account's institution; otherwise it isn't known.
  - Each file has a menu (right-click or ⋯ on the Mac, a long press on iPhone, where a swipe removes it too): *How It's Read…*, *Days…*, and *Remove*. *Days…* opens a sheet with the days the file is read as covering, whole months by default: *Starts on a day of its own* and *Ends on a day of its own* give the first and last day of a file that covers part of a month; the last can't be after today. *Cancel* puts them back.
  - No later step opens until every file has its account, and Continue says which file waits.
  - *Brokerage Transactions* reads a broker's transactions instead, one file at a time: the file on screen alone, with the others given in a menu to read next; *Bank Statements* reads every file given as statements again.
- **How It's Read** is a sheet for one file, large enough for the file's columns (a page-sized sheet on the iPad, at least 900 by 640 points on the Mac): "How export (3).csv is read", and for a bank it doesn't know "The bank isn't one it knows. Say what each column holds; the next statement from this bank is read the same way." Three menus in a row, each shown by an example: *Dates* (31 December 2025 in each pattern, "31.12.2025"), *Numbers* ("1.234,56", "1,234.56", "1 234,56", "1'234.56", "1234,56", "1234.56") and *Columns split by* ("Semicolon", "Comma", "Tab", "Bar"); the first reads the file as detected. A guess still to confirm has an orange ring, and choosing one of its readings confirms it. *More Options…* has the rest: encoding, the header row, rows left out, separators and date formats one by one, month-only dates and empty cells. Below, the file's first rows as written, a column per file column, each headed by the file's heading and a menu of what it holds (Date, Amount (+ in, − out), Money in, Money out, Description, Counterparty, Balance, Ignore), in the accent color, gray while ignored; amounts are right-aligned. A line under it says what was read ("All 58 lines read. With no balance column, the balance follows on from Girokonto's last check-in.", or how many lines can't be read, in the warning color). Changes show at once; *Cancel* puts the file back as it was when the sheet opened, *Use* keeps them.

  On iPhone it starts with what it recognized: "✓ 6 columns recognized", with what they are and how dates and numbers read under it ("Date, money in, money out, description, balance. Dates read as 31/12/2025, numbers as 1.234,56."), and *Change…*, which shows the three menus, *More Options…* and each column with its menu. Under them *Read as*: the first three lines as they're read ("1 Oct · Rossi Immobiliare −950,00"), then the line that says what was read. A setting that doesn't work, a guess still to confirm, a file no line can be read from yet, lines that can't be read, or a balance column that doesn't add up shows the menus at once, with a warning in place of the check, and they stay open once it reads.
- **Review** checks every statement together before anything is written, under "Does this look right?" and what importing does ("26 months for 3 accounts, Jan 2025 to Feb 2027. Nothing is saved until you import."):
  - What stops the import comes first, when something does: the library's banners, what's in the way, formats to confirm, and a card per file that needs the balance before its first line, with its field (kept once a balance is given, so a mistyped one can be corrected).
  - **Came in and spent, 2026:** a pair of bars for each month of the import's last year, from January, as So far will count them with the files imported: what came in in the accent, what was spent in grey, the month not over yet lighter. No amounts on the axis.
  - **Conto Fineco, balance** (not on the iPhone): one account's balance through the year by the files as a line, and its values before the import as rings, *From the file* and *Your check-ins*: ink where the files give the same balance that day, orange where they don't. The account is the first whose values the files disagree with, else the first.
  - **A banner for each value the files disagree with:** "Conto Fineco, 31 Mar 2026: the file says 12.480,20 €, your check-in says 12.515,25 €", how much higher or lower yours is, and whether every other month agrees, with *Use the File's | Keep Mine*. Past three, the rest fold into "And 4 more values differ." with *Show All*, *Use the File's for All* and *Keep Mine for All*. On the iPhone, the title over "The file says … Your check-in says …", and the choice below.
  - **The accounts:** each account the import changes, with *New* when the import creates it or gives it its first values, its months ("21 · 1 kept as yours · from transfers"), its balance on the files' last day, and its change since the year began. On the iPhone, the balance over the change.
  - **The bar:** *Remember these banks and senders for next time* (on by default; "Remember banks and senders" on the iPhone), *Back* and *Import*. With it on, the import saves each file's profile with every file's rules, as one undo with it ([IMPORT.md](IMPORT.md#remembering-banks-and-senders)).
- **Done** is a page of its own, with no steps along the top and no bar: a check, "Imported 26 months for 3 accounts", what was saved this year with the import ("In 2026 so far you saved 12.300 € of the 41.350 € that came in after tax: a savings rate of 30%."), the answer after an import (above), and **Remembered for next time**: how each new bank's statements are read ("How export (3).csv is read", for its bank's next statement). Rules and answers come from the command line (`retire import statements --class`, `--move`), and a month's lines change one line at a time ([Your months](#your-months)). Then *Undo Import*, which asks first and goes back to Review with the files as they were, *Open So Far*, which opens So far, and *Done*, which closes a sheet and starts a new import on the page. On the iPhone, a wide *Done* over the other two. Undone with later changes kept, it says what stayed.

Several bank statements chosen or dropped at once, of one account or many, import together ([IMPORT.md](IMPORT.md#several-statements-at-once)), with the same steps:

- **Files** lists them as above, in the order they're imported, then those waiting for their account.
- **Review** shows them all together, and Import waits while two files cover the same days or another file needs a format confirmed or its balance before the first line.
- **Accounts**, when a file proposes opening an account earlier or closing one, shows one statement at a time too, opening on the first that proposes one.
- **Done** says "Imported 13 months for 2 accounts", with *Undo Import* for them all. When the latest month it brought has transactions without a category it says how many, with *Sort 5* ([Sorting](#sorting)). While pay gets a job, pay without one is there too, with *Give It a Job* ([Giving pay a job](#giving-pay-a-job)). Each file's profile is saved with the import when *Remember these banks and senders* is on.

The iPhone takes the same steps as the Mac, for every kind of file: a file a saved profile fits exactly is read with it, and Continue goes through the steps to Review.

## Settings

Each page of Settings has a row: its emoji, its name, and what's set there now ("Synced on 3 devices", "34 categories in 9 groups", "Monthly and yearly"), so most visits end there (`SettingsPage`, `SettingsWords`).

- **iPhone** (the layout with tabs): one short page. First a card with the switches of *General*, then a card with *You*, *Sync*, *Categories*, *Check-ins & prices* and *Notifications*, and one with *Plus*, *Files & backups* and *About*. A dot on *Sync* says that something there needs you.
- **Mac and iPad** (the layout with a sidebar, which a large iPhone on its side has too): the same rows in a sidebar, *General* first, and the chosen page beside it: the Settings window on the Mac, a sheet on iPad.

| Page | Contents |
| --- | --- |
| General | This device's switches, each with a line under it: *Start with amounts hidden* (the eye on every page hides and shows them at any time), *Ask for Face ID* ([the app's lock](#the-apps-lock)), on iPhone and iPad *Cover the app in the app switcher* (the whole screen is covered while the app isn't active; left out while the lock is on, which covers it too), and on the Mac *Show your last Monday in the menu bar* ([The menu bar item](#the-menu-bar-item)). |
| You | Name and birth date (*Add Your Birth Date* until there's one; without it the row says "Your birth date is missing"), then country (it picks the default inflation index), base currency, and **Inflation**: *Automatic: Italy* (the tax residence's index, else the base currency's; `inflationIndex` left out) or a choice of the euro area and every country with an index: an HICP, or the United States' and the United Kingdom's CPI. Saved in `library.json`. |
| Sync | [The Sync page](#the-sync-page). While sync is off, its row says where the library is: only on this device, or in iCloud Drive in files that aren't encrypted. |
| Categories | [Categories](#categories): the app's and your own, each with what's inside it, and what sorting remembers. A category isn't deleted, since lines keep it: hiding it is enough. Saved in `library.json` ([IMPORT.md](IMPORT.md#categories)). |
| Check-ins & prices | This device only. **A value is old after**: *45 days* (the default), *3 months*, *6 months* or *A year*; an account whose latest value is older is listed under what's to do and marked stale in the accounts. *Fetch prices when a check-in opens*, and what leaves the device for it. Then where prices come from: *Yahoo Finance (unofficial)* (so named wherever a price source is chosen or shown with an instrument; the footer says it has no official interface for apps and may stop working), also for crypto, gold-api.com, ECB via Frankfurter, and for inflation *Eurostat HICP, BLS (US), ONS (UK)*. |
| Notifications | See [Notifications](#notifications). Its row says "Monthly and yearly", "Monthly", "Yearly" or "Off". |
| Plus | Whether you have [Plus](#plus) and until when ("Lifetime", "Yearly, renews 3 Oct 2027", "Free month, until 3 Nov 2026", "Yearly, renewal pending", "Not yet"; the dates are hidden in feedback screenshots), *Get Plus…* (the paywall) without it, *Restore Purchases*, and what Plus adds. |
| Files & backups | First what went wrong, when something did: files with problems and merged conflicts. The newest 5 backups (*Show All N Backups* lists the rest; each with *Restore…*: after a confirmation that says how many files go back and to which day, the files as they are now are copied to a `restore` backup, then the backup's files are put back as they were, over any later changes, and the files it didn't have are deleted; a backup with a copy of an unreadable `library.json` can be restored while the library is read-only, which fixes it). *Export as CSV…*: a sheet that writes the library as CSV files ([schema/README.md](schema/README.md#csv-export)), zipped as *Last Monday CSV 2026-09-30.zip*, with *Share…* and on the Mac *Save…*. Then the library: its location, *Show in Finder* (the library folder, `library.json` selected) or *Show in Files* (iPhone and iPad, a library in iCloud Drive only: Files can't see Application Support), where to find it yourself (*iCloud Drive › Last Monday*), whether it's saved, and the file format docs. |
| About | The version, the library's format and *Acknowledgments* (the licenses of the libraries that encrypted sync uses), and under them: "Results are estimates from a simplified model with the returns, taxes and pensions you enter. Plans take your income and pensions after tax, and tax your investments at the rates you set. They aren't financial, tax or legal advice: check important decisions with a professional." Debug builds also have Feedback here. |

**Test profiles** are on *About*, in Debug and TestFlight builds only, after tapping the version seven times, and while a profile is open: *Your library* and each test profile, the one open ticked (tapping one opens it), *New Profile…* (a name, then it opens at first launch), *Start “name” Over…* for the profile that's open (after a confirmation, its library and settings are deleted and it opens at first launch), *Delete* in a profile's context menu, and *Hide This Section*. A profile's library is on this device only, never in iCloud Drive, and its settings are its own; the widgets and notes stay the real library's. While one is open, a strip along the window's top (its bottom on the Mac) says "Test profile “name”" with *Leave*. See [App/README.md](../App/README.md#test-profiles).

### The app's lock

*Ask for Face ID*, in Settings (*General* on the Mac and iPad): a setting of the device, off by default. It's named after what the device has: Face ID, Touch ID, or its passcode (on the Mac your password). When Face ID or Touch ID doesn't know you, the passcode works too.

- **Turning it on** asks once, so nobody turns on a lock they can't open. A device without a passcode has nothing to ask for, and says so.
- **When it asks:** at each launch, and on iPhone and iPad also each time you come back to the app. On the Mac, where the screen has its own lock, only at launch.
- **What shows meanwhile:** "Last Monday is locked", and *Open* to be asked again after a "no". On the Mac also in the Settings window and the menu bar item's panel. Sheets and what you typed in them are kept behind it. On iPhone and iPad the app switcher shows the app covered, so *Cover the app in the app switcher* isn't offered meanwhile.
- **What it doesn't do:** it covers the screens, and doesn't encrypt the library's files. Widgets, notes and the date in the menu bar still show. Without a passcode on the device any more, the app opens without asking.

### Categories

In Settings, and from *Edit* on [Budget](#budget).

- **A card for each category**, in its color, with what's inside it. Tapping one shows them under it, with *Add to Food…* and *Change Food…*. *Change Food…*, or tapping one inside it, opens its page: its name, its emoji, its color, and *Offer it when sorting*. *Add Category…* adds one.
- **Hidden** ones are listed apart. Hiding a category hides what's inside it too. What's in them stays there.
- **What sorting remembers**: what *Remember it for the next import* made, by the words it looks for ([IMPORT.md](IMPORT.md#bank-statements)). The same rule of several accounts is one. A rule's page sorts the next transactions into another category, or forgets the rule. The transactions you have stay as they are.

### Changed on two devices

Two devices can change the same thing before they sync. What needs no answer is settled ([SYNC.md](SYNC.md#what-the-app-asks)). The rest is asked where the number shows, and nothing waits for the answer: the value that counts until then is used everywhere.

- **Today** lists each question first under what's to do: "Fondo pensione, Two balances for 30 September (Choose)", "September check-in, Done on two devices, 3 balances differ (Compare)", "Conto Fineco, Two imports, off by 42,90 € (Check)".
- **An account's page** shows the other value beside the one that counts, "also 18.775,12 € on your MacBook", with *Choose*.
- **A month's lines** that don't add up and may have a payment in twice offer to check it.

Each opens a sheet, and *Decide Later* closes it without an answer. A sheet that's open closes when another device's answer arrives:

- **Which balance is right?** The account and the date, the values with their device and time, the one that counts marked "Counts until you choose", *Type Another Amount…*, the balance before to compare with, and *Net worth with this*. For a plan's amount or age, each option says the last Monday it leads to.
- **You checked in on two devices.** The accounts that differ, a column for each device; *Use All* (on iPhone *All From MacBook*) or one by one. On the Mac the difference is a column too.
- **Is this the same payment?** The two lines, their dates and imports, and that the month adds up with one of them. *Same Payment, Count It Once* or *Two Payments, See All Lines*, which isn't asked again unless it's undone.

After an answer a banner says what counts, with *Undo*, until it's dismissed or the app closes. An answer or an *Undo* that comes after another device answered, or after the value changed, changes nothing, and the banner says so, without *Undo*. A sheet that stays open says it too: when the value changed, or when a check-in still has two accounts or more to choose for.

### The Sync page

*Settings*, *Sync*: SyncKit's shared page, the same in every j23n app. While sync is off it says what sync does, with *Turn On Sync*, *Join Another Device* and *Use Recovery Code*. Once it's on: whether everything is where it should be, the devices with *Add a Device…*, the recovery code, and *Turn Off Sync…*, which leaves the library on the device. **Storage** says how much room the library takes on this device, whether sync is on or not: *Library*, *Backups* and *Sync’s copy*. The files of a library in iCloud Drive don't count. Whatever needs you is a card at the top, counted on the gear and on the way here. The app adds its own sections ([SYNC.md](SYNC.md#setting-up)): **For you to choose** (the questions above), **Settled for you**, and the library that was in iCloud Drive. A settled row says what happened and offers a way out: *See Lines* for a month imported on two devices, *Use Other* for the value that didn't count, *See Both* for a note, *Remove* for what was deleted on one device and changed on another ("Deleted on your MacBook, but changed on your iPhone. It stays."; an account stays "without what was deleted with it"). For an account, a plan or an instrument, *Remove* asks first, by its name, and deletes it as its own screen does. They're listed for 30 days. The footer says "None of these change your net worth or your plan" when that's so.

## Plus

The app is a free download with a paid tier, Plus, bought in the app with StoreKit 2.

- **Free:** tracking, budgets, check-ins, import, widgets, and one plan with its answer, and So far (each year against the yearly baselines check-ins save).
- **Plus:** more plans (*New Plan* and *Duplicate* when there's a plan already, and *Save as a New Plan…* or *Keep as a New Plan…*), *Try a change*'s levers and ideas, stopping on a day you pick, and *Export Calculations…*. `PlusFeature` is the one place that says so. Without Plus the levers rest at the plan's values, with *Move the Levers…*.
- **Products:** *Yearly*, an auto-renewing subscription (about 35 EUR/USD) with the first month free for new subscribers, and *Lifetime*, a one-time purchase (about 100 EUR/USD). The trial is a month because the app's rhythm is the monthly check-in: a month lets you see Plus work once before you pay. The prices are the App Store's, in your storefront's currency.
- **The paywall** opens only from an action that needs Plus, or from Settings' *Get Plus…*; never at first launch. Its title names what was asked for ("Trying changes comes with Plus"), then what's free, what Plus adds (a line each), *Yearly* ("First month free, then 34,99 € a year", or "34,99 € a year" once you've had the month, asked again each time it opens) and *Lifetime* ("99,99 € once"), that the subscription renews until cancelled and that your plans and files stay yours either way, and *Restore Purchases*. *Not Now* closes it. Once Plus is bought, restored or approved, it closes and what was asked for goes on (the levers move, the plan is made).
- **Who has Plus** is one answer (`PlusStore`, from `Transaction.currentEntitlements`): the lifetime purchase, or the yearly subscription, its free month included, for as long as the App Store lists it. That includes a Billing Grace Period, while the App Store retries a renewal after the period has ended; Settings then says "Yearly, renewal pending". A refund ends it. Screens never ask StoreKit themselves.
- **When Plus ends,** every plan and file made with it stays: plans can still be opened, edited and calculated. Only Plus's actions open the paywall again.
- **Files stay free.** Nothing in the library's files depends on Plus, and the CLI has every feature.

## Notifications

Notes that remind you of your goal and the way there, never of the app: a few a month at most, local notifications on this device only (so you aren't told twice), worked out by `NotePlanner` (Glance) from the widgets' snapshot. They're scheduled again at launch, after a check-in or a new answer, and when the settings change. A note never shows an amount: ages, years, months and percentages only, and a milestone that is a round amount is named by what it is.

**Settings › Notifications.**

| Section | Contents |
| --- | --- |
| Each month | *Monthly note*, its *Day* (*Last day of the month*, the default; 1 to 6 days before the last; or day 1 to 21. A check-in in a month's last 7 days is for that month, and one before them for the month before, so later days count back from the month's end and a note never skips a month. A day saved past 21 counts back from the last of a 30-day month, at most 6 days) and *Time* (19:00). "When your check-in is due: where you stood at the last one, what's next, and the files to import." |
| Once a year | *Your year* ("Early January, your year in review"), *Birthday* ("How far your last Monday is"), *Records anniversary* ("How far you've come since you started"), *Plan check-up* ("A year after your plan last changed") |

The footer: "Notes show ages, years and percentages, never amounts. On this device only, so you aren't told twice." Turning a note on asks for permission first; when notifications aren't allowed, nothing turns on and the screen says "Notifications are off for this app. Turn them on in the system settings to get notes." Onboarding turns on the monthly note and *Your year*; Today offers the yearly ones once ([Today](#today), *Keep your goal in view*). First launch's *Keep it in view* step shows this month's note as it would come, with the answer in it, and turns on the monthly note and *Your year* when ticked (both are, at first).

**The notes.**

- **Monthly** (on the chosen day and time): "September check-in", "Your last Monday is 21 March 2044, 2 years sooner than in January. 5 years of spending is 80% there. Import September's files to see where you stand." An answer recorded without a day has the age: "You could retire at 54". The earliest age is compared with the year's first check-in, or with the one a year before when this is the year's first. The milestone sentence only when the next one is 80% there or more. Touched and held, it shows a picture: the age at the last 12 check-ins as a step line, and the next milestone when it's close. *Import Files* and *Open Today* are its actions; tapping it opens the check-in. Without an answer yet: "Import September's files, then calculate your plan to see when you could retire." When every open account in net worth takes typed values, not counting starting estimates, which take them whichever way you keep up (`CheckInGlance.typesValues`), the notes ask you to type instead: "Type your balances to see where you stand.", "Type your balances, then calculate your plan to see when you could retire.", "Catch up by typing your balances: one check-in covers those months.", "One check-in covers the months since then, whenever it suits you." and "Type December's balances, then see how your 2026 went." The note asks for the month a check-in on its day is for: its own month in the month's last 7 days, else the month before, so with *Day* 5 the 5 November note is "October check-in", and none comes on a day when that month is done.
- **Catching up:** with 2 or 3 months owed, the monthly note asks for them together ("Catch up by importing August's, September's and October's files together."); from 4 months owed, one note a quarter, "The months since then import together, whenever it suits you." Never a growing pile of nags.
- **Your year** (3 January, 10:00): "Your 2026", "You could retire at 54, 2 years sooner than a year ago. You saved about 8 months of expenses and passed 3 milestones. See your year." It opens last year on [So far](#the-year). Before December's check-in: "Import December's files, then see how your 2026 went."
- **Birthday** (10:00, with a birth date): "42 today", "Your last Monday is 21 March 2044, about 15 years away.", or for an answer without a day "Your last Monday is about 15 years away: you could retire at 54, in March 2042, in 9 of 10 futures."
- **Records anniversary** (the first record's day, 10:00): "Five years of records", "Since October 2021 the age you could retire at went from 58 to 54, and you went from 21% to 58% of what retiring today needs."
- **Plan check-up** (a year after the main plan last changed, then each year, 10:00): "Base case, a year on", "Your plan last changed in October 2025. Do its pay, spending and retirement age still fit your life? A few minutes keeps the answer honest." It opens the plan.

At most one note a day: the monthly note keeps its day, and a yearly note that falls on it moves to the next free day. Notes are planned for the next 12 months.

## Design system

**Look.**

- System components and Liquid Glass on iOS 26 and macOS 26: a floating tab bar and toolbars, sheets with detents, and the sidebar.
- Glass is only for controls that float above content (floating buttons). Content (numbers, charts, forms) sits on plain surfaces, where it's most legible.
- **Surfaces.** White cards on a light grey page (`#f2f2f7`), as the system's grouped lists draw them; black and `#1c1c1e` in dark mode. Cards have large corners (22 pt) and no border on iPhone and iPad, and smaller corners (12 pt) with a hairline edge on the Mac (`cardSurface()`). Everything on a screen sits on a card, a chart included; nothing floats on the page except the screen's title and its picker.
- **Rows before tiles.** Figures are rows on a card (`CardRows`, `CardRow`): the label on the left in ink, the value on the right in grey, a hairline between rows. No grids of figure tiles, except the tiles [Tiles](#tiles) lists. A card holds one idea; a screen has few cards.
- **One line.** A row's label and its value share a line when both fit in full; when they don't, the value goes under the label and both wrap, so neither is cut and a row never makes the page wider than the screen. A chip, a legend and a chart's labels stay on one line. Only sentences wrap, and a card keeps them to one or two.
- **Pages that give way.** Pages don't split into side columns: a wider page fits more tiles to a row ([Tiles](#tiles)), and a chart takes the page's width. Today's answer has net worth beside it, two rows high, only when a row has four slots or six; *Try a change* goes under the plan's answer when both don't fit. A legend's items wrap onto more rows at their own widths (`FlowRows`).
- **Type.** One type scale for every screen, card and tile (`Font.app`, `Typography.swift`), so the same kind of text is the same size everywhere. On iPhone and iPad it's the system's text styles, which follow Dynamic Type. On the Mac, whose own text styles are about three quarters of the iPad's (13 pt body, 10 pt captions) and don't follow Dynamic Type, it's the iPad's sizes at about 90%: large title 30, title 25, title 2 20, title 3 18, headline and body 15, subheadline 13, footnote 12, caption and caption 2 11. Forms and sheets opened from a page take the scale too, and text without a style of its own takes its body; the sidebar, toolbars and menus keep the Mac's own.
  - The screen's title is a large title. The answer's date on Today is the one hero, 64 pt heavy ([Today](#today)).
  - A heading on the page, between cards ("Your life ahead"), is a bold title 2 (`Font.pageHeading`).
  - A card's title is a headline (`Font.cardTitle`, `SectionHeader`), on every screen.
  - Rows and sentences are body text; a row's second line and secondary words are subheadlines; captions, notes under a card and footers are footnotes; a chart's legend is a caption, its axis labels and callout caption 2.
  - A figure, on a card or a tile (an amount, a date, an age, a rate or a few words), is a bold title 2 (`Font.figure`), one size for all.
  - A tile's text is a step smaller than a card's ([Tiles](#tiles)).
  - Secondary text is grey (`#55555e`), captions and axis labels lighter (`#8e8e96`). The accent is one blue (`#0a64d8`).

**Numbers.**

- The system font. Large standalone numbers use its default figures; columns that must line up (tables, axis labels) use tabular figures (`.monospacedDigit()`).
- Formatted for your locale and base currency: in Italian, `312.480 €`, with decimals only where they matter (account detail).
- **Quantities and unit prices** read the same everywhere (account holdings, the trades list, the instruments, the import's review; `QuantityFormat`): a quantity has up to 8 decimals, trailing zeros trimmed (`0,10383916 BTC`, `412,5 sh`); a unit price (or an average cost per unit) is money in its own currency, with the currency's symbol, 2 decimals from 1 up (`73.785,11 €`, `165,00 $`) and 4 significant digits below (`0,004312 €`). The import's preview shows prices as read from the file.
- A label and its value are one piece of text ("Average cost 101.437,74 €"), so they wrap together; a line too narrow for both breaks between the label and the value.
- Charts use compact numbers (`312k`).
- Zero never has a sign: an amount that rounds to zero reads `0,00 €`, never `−0,00 €`, and an axis never reads `−0`.
- Dates in "since …" leave out the year only when it's this one: "since 30 Sep", "since 30 Nov 2021".

**Changes.** Always a sign and an arrow as well as colour: ▲ +4.210 in the success-green text colour, ▼ −240 in red. Never colour alone. A change that shows as zero gets neither: `0 €`, in grey.

**Fields.** Every field you can type in looks like one: it has a rounded 1 pt outline that turns into a 2 pt outline in the accent while you type (`typedFieldOutline`). In a form, its row has its label on the left and the outlined field on the right, with a grey prompt ("0") while it's empty and the currency or unit after it, so the label stays once a value is typed (`FormNumberField`, `FormTextField`). Outside a form, on a card, an amount's field has the currency's symbol before it when the account is known (`OutlinedAmountField`): a check-in's typed balances, the bank's balance and the broker's cash in a month, the balance before a file's first line in the import, a line's note. An estimate the app filled in, such as a belongings account's in the check-in, is in the accent with a dashed outline until it's typed over. Every text field draws this way, through the shared fields or `outlinedField()`; only an alert's field is the system's. A choice from a menu where the value is what you're picking (a trade's instrument, an instrument's currency, the account money moved to, what a column or a broker's word holds) is a tinted pill with ⌄, "EUR ⌄" (`PillPicker`, `PillLabel`), whose menu lists the choices with a check on the one chosen. A date is the system's grey date pill.

**Colour in charts** follows the dataviz reference palette, in light and dark variants.

- **Asset classes** have fixed colours everywhere in the app. Their order is also the stacking order, from bottom to top, and was chosen to pass colour-blindness checks between neighbouring bands:

  | Cash | Bonds | Equity | Gold | Crypto | Real estate | Other | Debt |
  | --- | --- | --- | --- | --- | --- | --- | --- |
  | blue | orange | aqua | yellow | magenta | green | violet | red |

- **Retirement income** stacks its sources in a fixed order, each in its own slot of the same palette, so neighbours in the stack are neighbours in the validated order: withdrawals blue, work orange, pensions aqua, windfalls green, other red. The taxes on top are a neutral grey (the secondary ink colour), which stays apart from all eight hues in light and dark. Each band is a wash of its colour with a 2-point line in the colour along its top and a 2-point gap above the line, never a saturated block; net worth by asset class is drawn the same way.
- **Lines and small marks** (the lines along stacked areas, legend swatches, dots, the allocation bars) need 3:1 against what they sit on, the card or the page. In light mode orange, aqua, yellow and magenta don't all reach it, so they use a darker step of the same hue there (orange `#d95926`, aqua `#199e70`, yellow `#ba7e07`, magenta `#d55181`); washes keep the lighter step, and in dark mode every hue already reaches it. Checked as a set on both surfaces with the dataviz validator.
- **Changes** (the bars since the last check-in) use the positive and negative colours, with a sign and an amount in ink beside each bar.
- **Everything else** is one hue (blue) with labels: allocation by account group, fan charts (the bands are lighter steps of blue).
- **Your actual history** is always drawn in ink, not a series colour, so "what happened" never looks like "what was projected".
- **Status colours** (warning, error) appear only with an icon and a label.

**Charts.**

- Swift Charts, with thin marks: 2 pt lines and rounded bar ends.
- Faint gridlines; marker rules are solid hairlines, never dashed.
- A value axis always includes zero and has round ticks whose labels read apart; flat or near-zero data gets a sensible span (0 to 1 at least), never a sliver labelled "0, 0, −0, −0".
- **Domains fit the data.** A time axis spans the dates shown (or the chosen time span), an age axis today's age to the last age simulated, never from 0.
- **Ticks fit the width.** Years every 1, 2, 5 or 10, or months for a span of a year or two (January says the year); ages every 5. Never a label per bar.
- **Labels never collide.** Marker labels sit above the data, in room the value axis keeps for them, staggered in up to two rows; a marker without room in either shows its icon, and its label is in the callout. A line's label goes at its end, outside the other marks: the time axis reaches past the data to make room.
- **Legends sit in a row of their own** above the chart, each swatch mirroring its mark (a line for a line, a block for an area), names in text colours. A single series has none: the title names it.
- **A projection's value axis** fits the history and the median, its top about a tenth above the higher of them, and keeps the 25% line in view at the bottom. The bands may run off the top, cut at the chart's edge, and the legend says "↑ Bands continue above". No log scale.
- A value that couldn't be worked out (a price or exchange rate missing) is never drawn as zero: an account's line has a gap there, and a total that adds up what it could is drawn dashed and grey. A note under the chart says what's missing.
- Direct labels on the last point as well as the legend, where they don't collide.
- Every chart can be read by dragging across it (`chartXSelection`) and has a VoiceOver summary (`accessibilityChartDescriptor`); while amounts are hidden, neither it, its audio graph nor its marks read them. The callout stays inside the chart, never over what's above it.
- No dual axes. When two measures need comparing, they get two charts.

**Uncertainty** is always a band, never just the median. The words are "in 9 of 10 simulated futures", not "90% probability".

**Privacy.**

- An eye button hides every amount with SwiftUI's redaction. It's in the toolbar of Today, So far, Ahead, the accounts and an account's page. Each amount draws as a placeholder, a bar as wide as the amount, and names, dates and labels that aren't amounts stay readable. In a sentence only its amounts hide ("You saved ▬▬▬ and markets added ▬▬▬."), and VoiceOver reads "amount hidden" in their place. Amounts that are left out elsewhere show as placeholders too, so the layout doesn't move when the eye turns on. Quantities hide as amounts do; percentages don't, and the change since the last check-in shows in per cent. The fields you type into still show what you type.
- Charts keep their shape and a relative value axis: net worth (and an account's value) in multiples of today's (`0`, `1×`, `2×`), the money in the plan (Ahead's chart, the plan's fans) in multiples of today's money in the plan, retirement income in multiples of the spending. Those labels reveal no amount, so they're the one label left readable with the eye; every other label that would reveal an amount is a placeholder.
- It's the same redaction as the widgets' while the device is locked ([Widgets](#widgets)) and a feedback screenshot's: amounts are marked `.privacySensitive()`. A feedback screenshot (Debug builds) also hides the rest of the person's data: names, their records' dates, notes, the plan's ages and years, the words of sentences, and all of a chart's text; the app's own labels, headers, buttons and empty states stay readable.
- *Cover the app in the app switcher* (iPhone and iPad) covers the whole screen while the app isn't active.
- [The app's lock](#the-apps-lock), off by default, asks for Face ID, Touch ID or the passcode.

**Accessibility.**

- Dynamic Type everywhere; the large date and net worth scale too, up to a cap.
- VoiceOver labels read amounts properly ("three hundred twelve thousand euros").
- Reduce Motion turns off the number animations.
- Contrast checked in light and dark.

**Opening the library.** While the library opens, the screen says what it's doing, one step at a time: "Looking for your library in iCloud Drive…", "Downloading 52 of 140 files from iCloud Drive…" with a bar and the bytes ("1.3 MB of 3.4 MB"), then "Reading your library…". A library already on the device goes straight to reading, in a blink. Files iCloud couldn't download are named under the bar ("2 files couldn't be downloaded: …").

If nothing moves for 20 seconds, the screen says why it may be stuck and what to do. It never dead-ends, and it never offers to create a library, which would duplicate the one that hasn't arrived:

```
╭──────────────────────────────────────────────────────────────╮
│ ☁ Still waiting for iCloud Drive                             │
│ Your library is in iCloud Drive, but 88 of its files aren't  │
│ on this device yet.                                          │
│ ┌──────────────────────────────────────────────────────────┐ │
│ │ Downloading 52 of 140 files from iCloud Drive…           │ │
│ │ ━━━━━━━━━━━━━━━━━━━━━━──────────────────────────────     │ │
│ │ 1.3 MB of 3.4 MB                                         │ │
│ └──────────────────────────────────────────────────────────┘ │
│ This can happen when:                                        │
│ • You're offline, or the connection is poor.                 │
│ • Cellular data is turned off for iCloud Drive               │
│   (Settings › Cellular).                                     │
│ • Low Power Mode is on, which can pause iCloud downloads.    │
│ • iCloud Drive is turned off for this app                    │
│   (Settings › [your name] › iCloud › iCloud Drive).          │
│ [        Try Again        ]                                  │
│ [      Keep Waiting       ]                                  │
│ [      Open Settings      ]   iPhone and iPad only           │
╰──────────────────────────────────────────────────────────────╯
```

- **Try Again** starts opening from the beginning.
- **Keep Waiting** asks iCloud again for the missing files and gives it another 20 seconds.
- **Open Settings** opens the app's page in Settings. The Mac names System Settings in the reasons and has no cellular reason.

**Empty states and first launch.** Every empty screen has one clear next step. First launch is one page, and ends on an answer: rough numbers, the date they make while you type them, then the date worked out in full. What makes it firmer comes after, on Today.

1. **Welcome**: SyncKit's shared page, the same in every j23n app: the icon, the app's name and "When could your last Monday at work be?". *Get Started* goes on, and *Join Another Device* gets the library from a device that has one. When iCloud has a library, joining it comes first.
2. **Your numbers** (`OnboardingNumbersPage`): "Rough numbers are fine", as sentences with blanks: "I'm 38, I live in Italy and I still work. I take home 3.400 € a month and spend about 2.600 €. I have 18.000 € in cash and savings, and 42.000 € invested. My pension holds 31.000 €, and 200 € goes in each month. State pension should pay 1.450 € a month from 67." The country, from the device's region, sets the currency and the ages; the state pension has its country's name. *I've stopped working* leaves out pay and what's paid into a pension. Under them, what you save ("You save about 800 € a month, a quarter of your pay.").
   - **The date** stays over the sentences on iPhone, and beside them on the Mac and iPad, on the dusk. It needs four numbers: your age, pay, spending, and something you have (0 counts). Until then: "4 more numbers and your date appears." Then it moves as you type: a few hundred futures of the library and plan *Continue* would create, in memory, dimmed while the next is worked out.
   - **Without a date**: "No date works out yet. Spending 430 € less a month would give you one, in 2047.", the first of a few lower spendings, down to half, that gives one, with *Try 3.870 € a month*, which types it.
   - Once you've stopped working it's "Does your money last?", "Yes." or "Not quite.", and what you could spend.
   - ***What This Assumes*** opens the rest, each with a default: when to stop, *As early as possible* or *At a set age* (30 to 85); spending once you stop, the same as now; the ages the pension opens and the state pension starts at; the tax on gains, prefilled for the country (`CountryDefaults`); the currency; and that your money lasts to 95 in 9 of 10 futures.
   - *Continue* is on with the four numbers, and off with a negative amount ("Amounts can't be negative."). It creates the library, the starting amounts as estimates and the main plan. The age is saved as a birth date half a year past your last birthday; Settings has the exact one. Nothing here is about sync, which is off until you turn it on ([SYNC.md](SYNC.md#setting-up)).
3. **The answer** (`OnboardingAnswerPage`), over the whole window on the dusk: the main plan runs in full ("Working it out in thousands of futures…") and records the first answer as a check-in does. Then "Your last Monday could be", the date, "At 64, in 9 of 10 futures.", one lever worked out already ("Saving 340 € more a month would make it 2050.", two quick runs of the plan as it is and saving more) and "It's a first sketch from your rough amounts. Your bank file makes it firmer." Without a date, "Your first answer" with "Yes." or "Not yet." Once you've stopped working, whether your money lasts ("Your money lasts to 95 in 7 of 10 futures. Your plan aims for 9 of 10.") and what you could spend. A plan that can't be calculated says why, with *Try Again*. *Back* returns to the numbers while the library holds only what first launch added; *Continue* then replaces it. *Open Last Monday* opens Today, with [*Make your date firmer*](#today). A library already in iCloud Drive opens with its own accounts and plans, and says so. The disclaimer is under the button.

**Starting estimates.** Each amount you have today becomes an account of its own, named "(estimate)" and tagged `estimate` (`StarterSetup`): cash and savings as a savings account, investments as equity, the pension as a pension fund available from its age, the home as property and its mortgage as a debt, both left out of the plan, so net worth counts the home's equity and the answer doesn't, and other debts as a loan, in net worth but left out of the plan, since spending pays it off. A pension that only has money paid into it is an estimate of 0. Each has one value on the day, written in one edit with a backup labeled `starting-estimates`, so they show and undo like an import's. Until it's closed, an estimate's value can be corrected by hand with *Type a Past Value…* on its page, or in the check-in, whatever its kind ([Accounts](#accounts)). The plan, "Base case", retires at the age chosen, as early as works, or at your age today once you've stopped working, spends what was entered (in retirement too, unless that was entered on its own), has a work phase paying the pay until retirement, the state pension from its age, and the tax rate. What's paid into the pension a month is a yearly contribution into the pension's estimate until retirement, paid on top of the pay (`onTopOfPay`), since it's paid before your pay reaches you (`StarterSetup.addPensionContribution`): the work phase pays what reaches your bank account, what pay less spending saves goes where it did, and the pension gets the contribution on top. A library that already has accounts or plans (synced from another device) keeps them and gets neither; outside the euro a plan needs spending entered. The first answer stands on the estimates, and its day saves no yearly baseline. After an import, Done offers to replace them ([Import](#import-mac-first)), and a plan's contribution into the pension's estimate goes into the pension that replaces it.

First launch left on its answer (the app closed after *Continue*) isn't shown again: the library opens as usual.

**Haptics.** A light tap on save, and when a lever moves your last Monday.

## Tiles

A figure at a glance: tiles sized on the home screen's grid of icons, as widgets are, 2 × 2 (small) or 2 × 4 (wide), in rows (`TileGrid`): two small tiles to a row on iPhone in portrait, and four or six on a wider page, never three or five, so a wide tile or two stacked half tiles always line up with the rows around them, and a tile stays near its iPhone size (at least 160 points wide) instead of growing with the page; a page with room for three but not four (the smaller iPhones in landscape) keeps two wider slots. A row that isn't full leaves its last slots empty. A row is as tall as a small tile is wide, at most 176 points, so a wider slot (the iPad upright, where a row still has two) doesn't make tiles taller; or taller when larger type needs it. Every tile reads the same way: a heading that says what the figure is on its own, the figure, and a line under the figure (`TileCaption`) that says what it's of or when, never beside it, so neither is cut. A line that pairs two parts ("▲ +36.210 € in a year", "91% there" and "early 2029", a bar's name and its amount) puts the second under the first in a slot too narrow for both (`LineOrStack`), and a milestone's name wraps, so no text is cut short. A figure that says it all with a few words is a half tile (1 × 2, `HalfTile`): its heading, the figure and its line, two stacked in a small tile's slot. A full tile takes its whole row, as a chart does. A tile has the card's corners and a pastel tint (`TileTint`: butter, mint, lilac, peach, sky and pink, each with its own ink and accent, in light and dark), or the plain card. Text is in the tint's ink, secondary text a little lighter, and a step smaller than a card's, as a widget's is ([Type](#design-system)): the heading a semibold footnote, lines subheadlines, the line under the figure a footnote, and every tile's figure the same size (`Font.figure`), so a row of tiles reads as one; bars and lines are in its accent, which reaches 3:1 on the tint. A tile's label leads with an emoji that says what it is: one per kind of milestone, 🎉 when one is passed, and one for each figure (🐷 the savings rate, 💰 what was saved, 🌤️ what moved it, 📈 or 📉 markets, 💶 what came in (💵 in dollars, 💷 in pounds, 💴 in yen), 🛒 what was spent, 🎯 how sure, 🏁 what's left, 🛍️ what you could spend, 🌱 interest). A tile that opens something is a button to where its numbers are explained. Where they are:
- **Today:** the next milestone and the next check-in, small, and *What changed* and a budget to try in the same style, in the columns of *The latest*. The page behind *What changed* has your pay and your net worth (wide each).
- **So far:** what you saved and what markets did, a quarter of a row each, and how far your last Monday moved, half a row; on iPhone two beside each other over the third. The milestones' sheet has the next milestone and saving nothing more wide, and a wide tile for each kind of milestone.
- **Ahead:** *What your plan says*, four of a size: spending you can afford, if you stopped saving now, needed to stop today and money left at the end.
- **An account** (iPhone and iPad): what its latest value saved, and its interest, as half tiles across the row.

## Widgets

The glance: how am I doing, without opening the app. On the home screen of the iPhone and iPad, the iPhone's lock screen, and the Mac's desktop and Notification Center. Tapping one opens the app where it belongs: *Last Monday* and *Net worth* on Today, *Check-in* on the check-in, *Next milestone* on the main plan, *Your month* and *Left in the budget* on Budget, and *Paid in cash* on [its page](#paid-in-cash).

| Widget | Sizes | What it shows |
| --- | --- | --- |
| **Last Monday** | small, medium; lock screen inline and rectangular | your last Monday, as the main plan works it out: "27 Mar 2051", with "At 63, 2 weeks sooner" when the date moved since the check-in before, else "At 63, in 9 of 10 futures" ("You could stop today" or "Not yet" when there's no date). The small one sits on the app icon's dusk; the medium one has the date in full ("27 March 2051"), the age and how sure, and how it moved ("2 weeks sooner since September"). On the lock screen: "Last Monday 27 Mar 2051" in a line, or "Last Monday", the date, and the age with how it moved |
| **Net worth** | small, medium, large; lock screen rectangular and circular | the total today, as on Today, this year's change (or the change at the latest check-in), and the last 12 months' month ends as a line in ink. The medium one adds "Last Monday 27 Mar 2051 · at 63" ("Your last Monday appears here." before there's one); the large one is everything at once, with the last Monday and how it moved. On the lock screen, the changes in per cent |
| **Check-in** | small; lock screen circular | the days to the next check-in, with how much of the month has gone ("Check-in · 8 days to go · October, due 31 Oct"); once it's due, the month and "Start check-in". On the lock screen, "26 days", or "Due" with the month |
| **Next milestone** | small; lock screen rectangular | the main plan's next milestone ([Milestones](#milestones)): "400.000 €", its bar, "78% there", "Typically by mid 2027". On the lock screen without its amount: "A round amount" |
| **Your month** | medium, large | the month against [its budget](#budget): "271 € left over", "You spent 3.762 € of 4.333 € and put 300 € aside.", the bar with a piece for each category, and the days to go. The large one has a row for each of six categories |
| **Left in the budget** | medium; lock screen rectangular and circular | "Left in December · 8 days to go", and three categories, each with a bar and what's left or over: those over their budget, then those with the smallest share of it left. A category that's about on budget, such as rent, comes last. On the lock screen the first of them by its name, in per cent, or the share left of the whole budget as a ring |
| **Paid in cash** | small; lock screen circular | "Paid something in cash?". It shows nothing of yours |

- **Where the numbers come from:** Today's. Net worth today, as of the day the app last wrote the snapshot ("Today", or "8 Oct" when it hasn't been opened since: nothing changes your values without the app), and the main plan's latest results, or else the answer recorded at the last check-in. Results calculated before the base currency changed aren't shown, as in the app. The widgets never open the library or run the plan: the app writes a small snapshot of what they show into an App Group whenever the library or the answer changes, and they draw it. What depends on the day, like the days to the check-in, is worked out each day from its dates.
- *Last Monday* keeps the kind of the countdown widget it took the place of, so a widget already placed becomes it.
- **Locked:** amounts draw as placeholders and changes show in per cent, as with the eye button; bars and lines keep their shape. Lock screen widgets never show amounts.
- **Empty states** say what's missing in a sentence: open the app ("Open the app to see your answer"), the first check-in, the plan's answer.
- **Tone:** as in the app. The date comes with how sure it is, or with how it moved; an earliest age that moved sooner is green, one that moved later is said plainly, in grey.
- The widget gallery shows made-up numbers, never yours.

## How it's built

- **State.** `@Observable` stores, created once and injected through the environment:

  | Store | Holds |
  | --- | --- |
  | `LibraryStore` | the in-memory library, edits, how far opening it has come, sync status, merged conflicts |
  | `PlanStore` | runs, their progress, results and what they were calculated from (up to date or not), headlines and baselines |
  | `CheckInStore` | the open check-in: its date and the prices fetched for it |
  | `PriceStore` | price fetching (wraps `PriceService`) |
  | `AppPreferences`, `AppNavigation` | this device's settings and hidden amounts, where you are in the app |

  An import in progress belongs to the Import screen.
- **Navigation.** One root view chooses between `TabView` (compact width) and `NavigationSplitView` (regular width and Mac). The screens themselves don't know which one they're in.
- **Mac layouts.** A Mac window can't be smaller than the minimum size of its content, so every page's content scrolls, and what's pinned to a page scrolls when there's no room (`OverflowScrollView`). The window's minimum is a fixed size rather than measured through the content (`FixedMinimumSize`). Tables on a scrolling page are as tall as their rows (`PageTable`, also on iPad for the plan debugger), so the page scrolls them; a `Table` is used only as a whole page (*Prices*, the import's columns). [App/README.md](../App/README.md#design-system) has the details.
- **Folders.** `App/Sources/` holds `App`, `Stores`, `Navigation`, `DesignSystem` (colours, number formats, spacing, amount text, cards), `Components/Charts`, `Features/<Feature>` (Today, Budget, SoFar, Accounts, Cash, CheckIn, Plan, PlanPages, Months, Import, Settings, Onboarding, Journey) and `Preview`. [App/README.md](../App/README.md) describes them and the stores' APIs.
- **Chart components**, reused everywhere: `NetWorthChart`, `FanChart`, `IncomeStackChart`, `WaterfallChart` (a headline and change bars), `BreakdownBars`, `Sparkline`. Their values, value scale and time span are Tracker's, tested on Linux; the layout in points (ticks, marker labels) is worked out in the app without SwiftUI.
- **The strips.** So far's years are one strip (`PlanCardStrip`): it scrolls, chooses a card and scrolls it into view, fits the money scale to the money between the screen's edges (Planner's `PlanStripScale`), and follows the pointer or a held finger for the read-out. The strip says where its cards are and what part of it is on screen (`PlanStripWindow`); Planner's `StripFit` treats the cards' lines as one graph and picks their values there, interpolated where the screen's edges cut them, falling back to the whole lines of the cards on screen when none has a point between the edges. The cards place their graphs alike (`PlanStripPlot`) and label their gridlines alike.
- **Previews.** Every screen has SwiftUI previews built from the made-up example library of the tests, which the app bundles.
