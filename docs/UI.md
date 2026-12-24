# UI

What the app looks like and how it behaves, on iPhone and Mac. The app opens in [the new design](#the-new-design); the sections before it describe the old one, still in Settings, and what both share. It's built with SwiftUI on iOS 26 and macOS 26, using the system's Liquid Glass look.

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

**iPhone:** a tab bar with three tabs. While a check-in is due or under way, it lives in the tab bar's accessory, so it's one tap from anywhere.

```
╭──────────────────────────────────────────╮
│ ◷ October check-in · due in 3 days    ▸  │  ← tab bar accessory (iOS 26)
╰──────────────────────────────────────────╯
   ◉ Today       ◷ So far       ↗ Ahead
```

- **Today:** your last Monday at work, where you stand, what changed and what needs attention.
- **So far:** how you've been doing, from your own records, against the main plan: the year, your savings rate, your money in and out, year by year, and your date at each check-in.
- **Ahead:** the plan, with its chart to the plan's end, What if, and your life ahead, chapter by chapter, for each plan.
- **Accounts** open from Today's *Net worth* row, on Today's stack: the list with net worth and the allocation, account details, adding and closing ([Accounts](#accounts)). The list's *More* menu has *Import Files…*, *Money In and Out* ([Your months](#your-months)) and *Instruments*.
- **Settings** opens from a gear button in Today's toolbar. It's rarely needed, so it doesn't take a tab. *Sync & backups* is in it, under Library: the library's banners (a sync conflict, a file that couldn't be read) open it there with *Review* or *Show details*, also from the check-in, which closes first and stays open. In an import they open it over the import, which is as you left it when you go back.
- The accessory shows the check-in's state, "October check-in · due in 3 days", "Continue check-in · 31 Oct", and opens it. It shows only while a check-in is due (within a few days of the month's end, or past it) or one is open, so it doesn't sit over every screen the rest of the month. Its month is that of the date it opens the check-in on: after missed months that's today, since one check-in covers them ("December check-in · ready to start"). The rest of the month, *Check In* in Today's toolbar starts one early. (Before iOS 26.1, which can hide it, it always shows: "Last check-in 30 Sep · next 31 Oct".)

**Mac and iPad:** a sidebar with a content area.

```
Today
So far
Ahead                                ← the main plan
Check-in                       •     ← while due or under way; dot when due
Accounts                  97.330     ← the total of the open accounts
  All Accounts                 9     ← the list, with net worth and allocation
  ● Cash               ◷  12.990     ← a group: its color dot and subtotal;
  ● Investments           71.300        ◷ when one of its values is stale
  ● Crypto & gold         13.040
  ● Pension · Property · Debts
Plans
  Base case                   63     ← the age of its latest answer
  Part-time from 50           62
Library
  Money In and Out
  Import…
  Instruments
  Sync & backups
```

- **Ahead** opens the main plan, or "create your first plan" when there are none; the plan's own row under *Plans* is then selected. *Plans* lists every plan with the age of its latest answer, once there is one.
- **Check-in** is a row while a check-in is due or under way, with a dot, and while it's selected. *New Check-in* (⌘K) starts one at any time.
- **Accounts in the sidebar.** The sidebar shows the groups, not the accounts, so it stays short however many accounts there are.
  - The *Accounts* header shows the total of the open accounts on the right: the groups' subtotals added up.
  - *All Accounts* opens the accounts list ([Accounts](#accounts)), with net worth, its chart and the allocation at its top, and shows how many accounts are open.
  - Under it, a row per group that has open accounts (Cash, Investments, Crypto & gold, Pension, Property, Debts), with its color dot, a small clock when one of its accounts' values is stale, and its subtotal on the right, on one line; a long name wraps. On iPad these rows are a size smaller than the places above them, so names have room beside their amounts. Subtotals and staleness are the same as in the list. Amounts are placeholders while they're hidden.
  - Selecting a group shows the list of its accounts alone, open and closed, without the net worth card. Selecting an account in either list shows its detail over it. Opening an account from elsewhere in the app shows its detail over *All Accounts*.
  - The sidebar follows the library, also when it changes on the other device: a group appears once it has an open account, and a selected group left without open accounts gives way to *All Accounts*. An account's detail open over it stays, so closing a group's last account leaves its detail on screen, over *All Accounts*.
- **Settings** is the standard Settings window (⌘,).
- **Menu commands:**

  | Command | Shortcut |
  | --- | --- |
  | New Account | ⌘N |
  | New Check-in | ⌘K |
  | Import… | ⌘⇧I |
  | Recalculate | ⌘R |
  | Hide Amounts | ⌘⇧H |
  | Duplicate Plan | ⌘D |
  | Export Calculations… | — |

- **Drag and drop:** dropping a CSV anywhere on the window starts an import.
- **Window size (Mac):** the window opens at 1200 × 800 and can be made as small as 900 × 600. Every page scrolls, with what's pinned to it (the import's column settings) scrolling too when there's no room, so no page makes the window taller than the screen.

## Today

The home screen. It answers the app's question with a date, your last Monday at work, then says where you stand and what changed. It has one layout at every width, the answer and then tiles ([Tiles](#tiles)); on iPhone, top to bottom:

```
┌──────────────────────────────────────────┐
│ Today                    Check In  👁  ⚙︎ │
│ ╭──────────────────────────────────────╮ │
│ │ Your last Monday at work      (dusk) │ │
│ │ 27 March                             │ │
│ │ 2051                                 │ │
│ │ At 63 · in 9 of 10 futures           │ │
│ │ About 25 years from now.             │ │
│ │ (← A year sooner since September)    │ │
│ │ ~~~~~~~~~~~~~~~~~ ◓ ~~~~~~~~~~~~~~~~ │ │
│ ╰──────────────────────────────────────╯ │
│ ╭──────────────────────────────────────╮ │
│ │ 📊 Net worth                          │ │
│ │ 312.480 €                     ╱‾‾╲╱• │ │
│ │ ▲ +36.210 € in a year     ╱‾‾╲╱      │ │
│ │ +4.210 € in September  ‾‾╱           │ │
│ ╰──────────────────────────────────────╯ │
│ ╭─────────────────╮  ╭─────────────────╮ │
│ │ 🛋️ Next milestone│  │ 🐷 Savings rate  │ │
│ │ 10 years of     │  │ 31%             │ │
│ │ spending        │  │ of what came in,│ │
│ │ ▇▇▇▇▇▇▇▇▇▇▇░░░  │  │ (▲ from 27%)    │ │
│ │ 80% there  2027 │  │ last 12 months  │ │
│ ╰─────────────────╯  ╰─────────────────╯ │
│ ╭ 💶 Your pay in September ─────────────╮ │
│ │ ● Came in          4.810 €    ╭───╮  │ │
│ │ ● Tax             −1.200 €   │39%│  │ │
│ │ ● Spent           −2.110 €   │saved│ │ │
│ │ ● You saved        1.500 €    ╰───╯  │ │
│ ╰──────────────────────────────────────╯ │
│ ╭ 🌤️ Your net worth in September ───────╮ │
│ │ ● You saved       +1.500 €   ▇       │ │
│ │ ● Markets         +2.950 €   ▇▇▇     │ │
│ │ ● Net worth       +4.450 €   ▇ ▇ ▇▇  │ │
│ ╰──────────────────────────────────────╯ │
│ ╭──────────────────────────────────────╮ │
│ │ ◷ Fondo pensione            (Update) │ │
│ │   Last value in May                  │ │
│ ╰──────────────────────────────────────╯ │
└──────────────────────────────────────────┘
```

Then the offer of the yearly notes, once there's an answer, and *Import your first values* before the first check-in. The check-in itself is the tab bar's accessory while one is due ([Navigation](#navigation)).

Where a row of tiles has four slots or six (the larger iPhones in landscape, the iPad, the Mac), the answer takes two of them on the left, and net worth two beside it, a tile two rows high that ends with it: the line under net worth's figures fills its height. With six slots, *Your pay* and *Your net worth* of what moved it take the last two, one above the other; with four, they lead the tiles under the answer. Net worth's tile is never smaller than two rows: two slots wide and two rows high beside the answer, wide where a row has two slots. Before there's an answer, its next step goes above, and net worth and what moved it take the first four slots. The smaller tiles follow under them: the next milestone, the savings rate, this year so far, and the next check-in over saving nothing more. Then *Needs attention* and *Coming up*. On the Mac, *Check In* is in the toolbar.

```
╭ dusk ─────────────╮ ╭ 📊 Net worth ────╮ ╭ 💶 Your pay ─────╮
│ Your last Monday  │ │ 312.480 €        │ │ ● Came in    ◯   │
│ 27 March 2051     │ │ ▲ +36.210 €      │ ╰──────────────────╯
│                   │ │        ╱‾‾╲╱•    │ ╭ 🌤️ Your net worth╮
│ ~~~~~~ ◓ ~~~~~~   │ │ ╱‾‾╲╱‾‾          │ │ ● You saved  ▇▇  │
╰───────────────────╯ ╰──────────────────╯ ╰──────────────────╯
╭ 🛋️ ─────╮ ╭ 🐷 ─────╮ ╭ 📅 ─────╮ ╭ 🗓️ ─────╮
│         │ │         │ │         │ ├ ⛵ ─────┤
╰─────────╯ ╰─────────╯ ╰─────────╯ ╰─────────╯
COMING UP
╭ 💰 ─────╮ ╭ 🛋️ ─────╮ ╭ 🧩 ─────╮ ╭ ⚖️ ─────╮
```

- **The answer.** The main plan's latest results, or else the answer recorded at the last check-in, in a card. A tap anywhere on it opens the plan. VoiceOver reads it as one, with "Opens the plan".
  - The card is the app icon's dusk (`DuskBackground`, shared with the widgets), its words in white over the horizon and the sun: "Your last Monday at work", then the date as the one big number, the day and month on one line ("27 March") and the year under it in the sun's light ("2051"), 64 pt heavy, growing with Dynamic Type and smaller only when it must: the Monday on or before the day the earliest age is reached, Glance's `LastMonday`. Under it how sure, "At 63 · in 9 of 10 futures" (`TodayText.ageAndFutures`), and how far away, "About 25 years from now." (`TodayText.away`, rounded to the nearest year from two years on, else in months; left out once it's passed). Beside tiles the card takes their height, and the horizon and the sun stay at its bottom, a band of the same height at any size, so larger type never runs into them. On a short screen (iPhone in landscape) the date is on one line, smaller, over a lower horizon. No ⓘ: the plan explains the answer, and carries the disclaimer.
  - Without a date (you could retire today, or no age works out) the card asks "Can I retire yet?" and answers "Yes", with "You could stop working today, in 9 of 10 futures.", or "Not yet", with "No age works out in 9 of 10 futures yet. The plan shows what would change that."
  - **How it moved:** a chip under it, white on the dusk, with how the earliest age moved since the check-in before the latest, against the age recorded there (Glance's `LastMondayMove`): "A year sooner since September" in blue, "2 years later since September 2025" in orange, "The same as in September" in grey. Not shown without an answer recorded at an earlier check-in.
  - **Status:** while the main plan calculates (a check-in's run, or Today's own), "Updating 34%" with a bar under the chip; when it can't run, "Can't be calculated: …". The date stays meanwhile.
  - **Before there's an answer** the card is titled "Your last Monday at work" and has one next step. Without a main plan: "Make a plan to see when you could retire." with *Create a plan*, which creates "Base case" from the latest check-in, makes it the main plan and opens it, as Ahead's *Create your first plan* does (when there are plans but none is the main one: "Choose a main plan to see when you could retire." with *Open Plan*, where *Set as Main Plan* chooses it; when the main plan's file couldn't be read: "Your main plan's file couldn't be read, so it has no answer." with *Show Details*, which opens Sync). Why *Create a plan* failed shows under it until the plans change. With a main plan not yet calculated: "Calculate Base case to see when you could retire. Each check-in then records its answer." with *Calculate*; while it runs, "Working out Base case… 34%"; a plan that can't run says why, with *Try Again* and *Open Plan*.
- **Calculating on its own.** Today calculates the main plan when it has no results, or when they no longer fit the plan or your data (after a check-in, an import or new prices), so the date shown is the latest ([Calculating](#calculating)). A plan that couldn't run isn't tried again here: it waits for *Try Again*.
- **Tiles.** Where you stand, as tiles ([Tiles](#tiles)): net worth (wide), then the next milestone and the savings rate (small each; when only one of those two has something to show, it's wide); then this year so far (small), the next check-in and saving nothing more (half tiles, stacked), and what moved it (two wide tiles). Where a row has four slots or six, net worth is two slots wide and two rows high beside the answer, what moved it beside it or under it, and the others follow under them (above).
  - **📊 Net worth**: the total, how it changed over the last 12 months ("▲ +36.210 € in a year", "since March" for a shorter history) and at the last check-in ("+4.210 € in September"), and the last 12 month ends as a line. With a pointer over the line (the Mac, an iPad with a trackpad), a rule and the dot mark the month end under it, and the figures are that point's: its total, its date ("31 Mar") and how it changed from the point before ("▲ +1.210 € since 28 Feb"). It opens the accounts. Net worth is today's, as the accounts list has it: each account's latest value, what it holds at the latest prices, so a value imported or a trade added since the last check-in, or prices fetched since, count. It animates when it changes (`.contentTransition(.numericText())`).
  - **Next milestone**: the main plan's next milestone ([Milestones](#milestones)), with how far there and when it typically comes, or the ones passed at the latest check-in. It opens So far.
  - **🐷 Savings rate**: the rate over the last 12 months, as the savings rate counts it ([PROGRESS.md](PROGRESS.md#money-in-and-out); "31%", "of what came in"), with its change against the 12 months before ("▲ from 27%"); its line says "of what came in, last 12 months". Left out while looking back is off ([So far](#money-in-and-out-year-by-year)) or until something has come in. It opens So far.
- **What moved it.** Two wide tiles on the card, from Tracker's `WhatMoved`: your pay at the last check-in, whose parts add up exactly to what it saved, and net worth's change, whose parts add up exactly to it. Each has a line per part that isn't zero, with a dot in its color, its name and its amount, and a rule over the line that adds them up, which always shows, as do *Came in* and *Spent* on the pay and *You saved* on net worth. Both open the accounts.
  - **💶 Your pay in September**, titled by the days the pay covers (or "… since 15 Aug" when they don't start at the end of the month before): the savings rate over the values dated since the check-in before (PROGRESS.md, [Money in and out](PROGRESS.md#money-in-and-out)). *Came in*, *Pension* (what was saved into pension funds and TFR), *Tax*, *Spent*, *One-off* (money from outside, such as an inheritance: saved, but neither came in nor spent), then *You saved*, which they add up to: what was saved over the days of the pay account ([PROGRESS.md](PROGRESS.md#money-in-and-out)), the one-off with it. They're the check-in's own days when that account has a value on the check-in before, and the two tiles' *You saved* are the same. After a check-in in the middle of that account's month or quarter, such as a car bought from a statement line, they start at its value before: "Your pay since 31 Dec", which counts the purchase and the money that paid for it, while *Your net worth* splits the change since the purchase. Beside them a ring of what came in, split into what the pay saved, spent and tax, with the savings rate in its middle, what the pay saved of the pay after tax ("39%", "saved"), which leaves a one-off out. Only when a cash or savings account in net worth records money in and out in the days. Tax is the tax recorded with those values and what moved into tax pots outside net worth over the pay's days, counted when it's paid, as the savings rate counts it.
  - **🌤️ Your net worth in September**: *You saved* (worked out from balances and trades, with a tax bill counted when it's paid: money moved between your accounts cancels out, a one-off counts and what a new account already held doesn't), *Markets*, then *New accounts* (what accounts whose records start in the days held then, and the change in what an account that started just before them started with, once a value in the days covers its days too), *Lost value* (belongings' depreciation) and *Other* (what nothing explains), or one *Other* for all of them when there are more than two, and *Net worth*, the change. Beside them the same as steps: each bar from where the one before ended, net worth's from zero.
  - While amounts are hidden, the ring and the steps keep their proportions; in a feedback screenshot they hide, and so do the titles.
  - **📅 Net worth change in 2026**: how net worth changed since 31 December of last year (in per cent while amounts are hidden), then what you saved (as the savings rate counts it) and what markets did. *Other* (what the records don't explain) and *Lost value* follow when they aren't 0, so the parts add up. From `Valuator.changeThisYear(asOf:)`, in Tracker. Not shown when net worth has no value by 31 December (a library started this year). It opens So far, on this year.
  - **🗓️ Next check-in**: a half tile with its date and how soon ("in 6 days", "tomorrow", "today", "ready to start"), or "Under way" with *Continue* while one is. It starts the check-in. Not shown before the first.
  - **⛵ If you stopped saving now**: a half tile with the coast age, "earliest age to stop", as Ahead has it ([Milestones](#milestones)). It opens So far.
- **Coming up.** Under the tiles, the main plan's milestones its median future reaches after the next one, a small tile each: what kind of milestone it is as its heading ("Your plan passes", "Saved", "You'll have", "Growth matches saving", "You could stop saving"), the milestone's name ("500.000 €", "10 years of spending") and when it typically comes ("typically late 2028"). As many as a row holds, and at least two. Each opens So far, where *All Milestones* is.
- **Saving as time.** What was saved, said as time of the main plan's retirement spending a year (`SavingAsTime`, in Glance). The check-in's ending says it with the amount and what markets did: "You saved 1.500 €, about 2½ weeks of expenses. Markets added about 7 more." (or "Markets took about a week."). Days below a week, then weeks, months and years, in halves below 3¾ and whole above, all "about". What markets added is counted in the saving's unit and said only when it rounds to at least a half of it; what they took is said in its own unit, from a day. Nothing without a main plan with spending, or when nothing was saved. An amount hides with the eye and the time stays, which doesn't give it away on its own; in a feedback screenshot the sentence hides as a whole.
- **Keep your goal in view.** Once there's an answer, once, while any of the yearly notes is off: "Retiring is years away. A few times a year, a short note can show how far you've come. Never amounts, never about markets." with the yearly notes that are off ticked (of *Your year*, *Birthday*, *Records anniversary* and *Plan check-up*; after onboarding, *Your year* is already on), *Turn On* and *Not Now*, and "Shown once. Settings › Notifications changes them later." *Turn On* asks for permission and turns on the ones ticked, leaving the others as they are. Either button puts the card away for good. See [Notifications](#notifications).
- **Your answer uses rough amounts.** Under the answer and the tiles, while first launch's starting estimates are open: "The amounts you entered at the start are still estimates. Type your real balances, or import your statements, and your answer is calculated again." *Type Balances* makes the estimates accounts of your own whose values you type, as the tour's *Type your balances* does ([Empty states and first launch](#empty-states-and-first-launch)), and starts the check-in; *Import Files…* opens the import, which can replace them.
- **Import your first values.** Before the first check-in: "Your accounts get their values from the files you import: bank statements, broker exports or a spreadsheet. Your history starts with them." with *Import Files…*. A library without accounts shows "No accounts yet" in place of the page, with *Import Files…* and *Add an Account*.
- **Needs attention.** Only shown when something needs you: stale accounts (not one that holds nothing: see [Accounts](#accounts)), accounts with problems in their trades, prices and exchange rates that are missing, old or couldn't be fetched (each opens Instruments, or the instrument, where they're fetched or typed in), sync conflicts that were merged, and plan warnings. Each is a compact row: what ("Fondo pensione"), why in a short line ("Last value in May"), and its action ("Update", "Fix", "Add Price", "Fill In"); the whole row opens it. On iPhone a warning icon leads and the action is at the trailing edge, in a card without a title; on the Mac and iPad the card is titled "Needs attention" with an orange edge, and the action is under each. The first three show, then *2 More*. An account whose trades have problems (more sold than held, an opening without a cost, a statement that differs from the trades: the notes its page shows) gets one item that opens it: "Directa · 2 problems with trades: More sold than held · VWCE differs from the statement". Prices and exchange rates missing on past month ends get an item each, which opens *Fill In Past Prices*: "Past exchange rates for US$ are missing · US brokerage isn't fully counted in your net worth for Jun 2018 – Dec 2021".
- **Hidden amounts:** amounts hide as they do everywhere else (`AmountText`, `DeltaText`): the *Net worth* tile's amount is a placeholder, its changes show in per cent and its line keeps its shape, and the ring and steps of *What moved it* and the milestone's bar keep their proportions, and the savings rate stays. The date, the ages and the futures have no amounts; in a feedback screenshot they hide.

## So far

How you've been doing, from your own records, always against the main plan (or the first plan, when none is the main one), one year at a time, on one page: the chosen year against what you planned in January, its tiles, the year month by month on a line, where its money went and what was spent in each category, its savings rate and money in and out by month, then year by year. Everything but *Year by year* is the chosen year's: no figure mixes it with the whole history, and only *Where your money went* can show its latest month or the last 12 months instead. See [PROGRESS.md](PROGRESS.md). The plan appears only as what you're measured against and as dashed reference lines ("your plan's 28%"), never as what's measured, so editing the plan doesn't change the past, only the lines it's set against. Money in and out is the library's, the same under every plan.

- **Where it opens.** At the top, on this year. Today's tiles open it there, the import's *Open So Far* opens it too, the *Your year* note opens it on last year, and Ahead's "21.572 € ahead ›" opens it. A year in *Year by year* opens that year at the top.
- **Nothing to show yet:** without a check-in, "So far starts with your first values. Import a file to add them."; without a plan, "So far follows your main plan. Create one first."

```
┌──────────────────────────────────────────┐
│ So far                                   │
│ ╭──────────────────────────────────────╮ │
│ │ (‹)        2026 so far           (›) │ │
│ │  Ahead of what you planned in January│ │
│ │                ⚑     ▅▆▇●           │ │
│ │ ▁▂▃▄▅▆▇▇┅┅┅┅┅┅┅┅┅┅┅┅┅┅┅┅┅┅┅┅┅┅┅┅┅ │ │
│ │ J F M A M J J A S O N D              │ │
│ ╰──────────────────────────────────────╯ │
│ ╭ 💰 You saved ───╮╭ 📊 Your money now ╮ │
│ │ 20.486 €        ││                   │ │
│ ╰─────────────────╯│ 338.600 €         │ │
│ ╭ 📈 Markets added╮│ started the year  │ │
│ │ 6.628 €         ││ at 311.486 €      │ │
│ ╰─────────────────╯╰───────────────────╯ │
│ ╭ 💶 Your pay in 2026 so far ─────────╮ │
│ │ ● Came in              52.400 €  ╭─╮ │ │
│ │ ● Pension               5.200 € │31%│ │ │
│ │ ● Tax                  −9.800 € │plan│ │ │
│ │ ● Spent               −33.000 € │28%│ │ │
│ │ ● You saved            14.800 €  ╰─╯ │ │
│ ╰──────────────────────────────────────╯ │
│ ╭ 🛒 Spent ───────╮╭ 🧭 Earliest age ──╮ │
│ │ 2.633 €         ││ 63                │ │
│ ╰─────────────────╯╰───────────────────╯ │
│ ╭ 🧾 Tax ─────────╮╭ ✅ Check-ins ─────╮ │
│ │ 17%             ││ 9                 │ │
│ ╰─────────────────╯╰───────────────────╯ │
│ Month by month           All Milestones │
│ ○ JAN Started the year       311.486 € │
│ ○ MAR 💪 Saved more than usual (9.121 €)│
│ ● APR 🏁 10 years of spending   reached │
│ ○ MAY ✏️ Plan changed          (64 → 63)│
│ ○ JUN 📉 Markets fell 4%      (−3.100 €)│
│ ● OCT Now                     338.600 € │
│ Where your money went                    │
│ ╭──────────────────────────────────────╮ │
│ │[2026 so far│ October │Last 12 months]│ │
│ │ 57.600 € came in. You saved 14.800 € │ │
│ │ of it, spent 33.000 € and paid …     │ │
│ │ Came in ▐═══▌Saved ════▌🏦 1.500 €   │ │
│ │  57.600 ▐═══▌Spent ════▌🏠 11.400 €  │ │
│ │         ▐═══▌      ════▌🛒 5.200 €   │ │
│ │         ▐═══▌Tax   ════▌❔ 2.300 €   │ │
│ ╰──────────────────────────────────────╯ │
│ Spending by category             a month │
│ ╭──────────────────────────────────────╮ │
│ │ 🏠 Home        ▲ 20 €     1.140 €  › │ │
│ │ 🛒 Groceries   ▲ 40 €       520 €  › │ │
│ │ ❔ Not sorted               230 €  › │ │
│ │ (Sort 14 Lines)                      │ │
│ ╰──────────────────────────────────────╯ │
│ Savings rate by month               2026 │
│ ╭──────────────────────────────────────╮ │
│ │ 30% ┤ █  ▃  █  █  █  ▄  █  ▅  ▆ ━━━━ │ │
│ ╰──────────────────────────────────────╯ │
│ Money in and out                    2026 │
│ ╭──────────────────────────────────────╮ │
│ │ ▇▅ ▇▅ ▇█ ▇▅ ▇▅ …  (in beside out)    │ │
│ ╰──────────────────────────────────────╯ │
│ Year by year                  in and out │
│ ╭──────────────────────────────────────╮ │
│ │ 2026 so far ▇▇▇▇▇▇▇▇▇▒    31%   ›    │ │
│ │             ▓▓▓▓▓▓█                  │ │
│ │ 2025        ▇▇▇▇▇▇▇▇▇▇▒   27%   ›    │ │
│ │             ▓▓▓▓▓▓▓█                 │ │
│ ╰──────────────────────────────────────╯ │
└──────────────────────────────────────────┘
```

### The year

Each year is measured against **your January plan**: the plan as it was at the year's first check-in, which the check-in keeps as the year's automatic baseline ([PROGRESS.md](PROGRESS.md#actual-vs-a-baseline)). It's named for the month it was kept in: "your October plan" when the year's first check-in came in October. A year without one is measured against a past baseline the library holds that starts before the year ends: "your 2021 plan".

The years run from your first record of an account the plan counts (a value, or a trade) through the latest check-in. The page opens at this one.
- **The year's card.** Its title ("2026 so far", "2025") and its verdict, each on one line: "Ahead of what you planned in January", "On track with …" or "Behind …", in orange when behind ("Ended ahead of what you planned in January" for a past year; a long verdict shrinks to fit, and keeps the line's height, so the card is as tall for every year), as [PROGRESS.md](PROGRESS.md#actual-vs-a-baseline) ("On track") puts it; left out while the year has no plan kept. ‹ › step through the years (⌘[ and ⌘] with a keyboard): on iPhone round buttons either side of the title, on the Mac and iPad at the card's right with *Today*, which goes back to this year. Then the year's chart across the card:
  - your money through it, an ink line from January: solid into each check-in, with a small dot there, lighter where it's valued from what you held and its prices, dotted where a price or a rate is missing (those holdings count as zero), with a larger blue dot at the last. A year without a check-in is valued from what you held and its prices, and the line runs through each check-in the check-in list shows and the end of every month without one (a value of another account alone, such as a pension fund's, adds no day), so what only a check-in can tell, like a bank balance, shows as a step at the next one. The line is the money in the plan as it was, in the base currency, as the milestones flagged on it and the year's change count it;
  - what you planned in January: its median, dashed in blue, from its start to the year's end, labelled "planned in January" on the side away from your line. It's in the same money: its median in the base currency on each day (from money of its start where an inflation index allows), with the accounts it doesn't compare (an account added since with an older history, one its plan leaves out) at their value. Between the two, a blue wash where you're ahead and orange where behind. Before a plan kept later in the year nothing is washed. This year's line ends at the latest check-in, and what was planned runs on to December;
  - a flag on the line where a milestone was reached;
  - the gridlines' amounts at the card's edge where nothing is drawn, with the decimals they need to read apart ("1,1M €", "1,15M €"; placeholders while amounts are hidden), on a scale fitted to the year's money and what was planned, not from zero;
  - the months' initials along its bottom.
  - **Reading the line.** The pointer over the chart (the Mac, an iPad with a pointer), or a finger touched and held on it (a light tap of haptics), then dragged, reads the line at the nearest check-in or month end: a rule, a dot and a callout that reads as the History chart's does over its history: the date and where the value comes from ("31 Mar 2026 · check-in", "30 Apr 2026 · from prices"), the money as the headline ("312.480 €"), "Not every price is known" when a price or a rate was missing, what was planned and the gap as rows, all in short amounts, then a milestone reached there, with its flag ("Passed 300.000 €."), and what changed that day ("55, a year sooner."). It stays inside the card. Amounts hide with the eye.
  - **VoiceOver** reads the card as its year and verdict, and the chart as a chart: its audio graph and chart details give your money at each point and what was planned.
- **Tiles** under the card ([Tiles](#tiles)), the year's alone: **💰 You saved** (mint: "20.486 €", "planned 13.463 € by now" this year, "planned 13.463 €" for a past one, and nothing under it while the year's baseline starts on its latest check-in, which has planned nothing yet; the same number as *Your pay*'s *You saved* below, the year's `PlanProgressYear.youSaved`: when money in and out was recorded in the year, what its pay saved and its one-offs, as the savings rate counts saved, else what the money in the plan saved; when money in and out start later in the year, both count from then, "since 1 Jul, planned 4.500 €" over the same days, and the pay is titled "Your pay since 1 Jul", or "Your pay in 2025 from 1 Jul"; when accounts the plan leaves out saved some of it, such as a mortgage's principal repaid, what the plan's accounts saved comes before what was planned, which counts only them: "3.050 € in your plan, planned 4.613 € by now", or "500 € out of your plan, …" when they lost money) over **📈 Markets added** (sky: "6.628 €", "expected 1.982 €"), half tiles, "You took out" and "📉 Markets took" (peach) when they're below zero; beside them **📊 Your money now** (or *Your money at the year's end* for a past year), small, your money in the plan with "started the year at 311.486 €" under it. Then, when money in and out was recorded in the year, **💶 Your pay in 2026 so far** (or *Your pay in 2025*), a wide white tile as Today's *Your pay* ([What moved it](#today)): a line each for what came in, what went into a pension and the tax when there's some, what was spent and, when the year had some, its one-offs ("One-offs 20.000 €": saved, but neither pay nor spent), then what was saved, which adds them up. Beside the lines, the ring of what came in split into what the pay saved, spent and tax, with the year's savings rate in its middle ("31%", "saved") over the plan's own rate ("plan 28%", the plan as it is now, for every year, as the charts' dashed lines; left out without one). Then **🛒 Spent** (peach: what the year spent a month, scaled from what its values cover as `retire spending` scales it, "2.633 €", with "a month, plan 2.700 €", the plan's spending while working, or "a month" when the plan is past working; when accounts the plan leaves out saved or lost money, what the plan's spending compares with comes before it, the spending with what went into those accounts: "a month, 3.283 € as your plan counts it, plan 2.700 €") and, when the year paid tax, **🧾 Tax** (peach: the tax as a share of what came in before tax, "17%", "of what came in"), half tiles; and **🧭 Earliest age to stop** ("63", "was 64 at the year's start" or "same as at the year's start") over **✅ Check-ins this year** (or *that year*: how many the year had, "each one's figures ›"), half tiles. *Check-ins* opens the year's check-ins as a table in a sheet, newest first (*Month*, *Money*, *You saved*, *Markets*, *Age*, *Moved*). Typed savings or investment accounts leave out the pay, spending and tax tiles ([Money in and out, year by year](#money-in-and-out-year-by-year)).
- **Month by month**, after the tiles: the year on a line down the left, like *Your life ahead*, a row each on a card: the month in capitals, what it was, and its figure. First where the year started ("Started the year", or "First values" in the year of the first record, with the money then); then, in the order they came, the milestones it reached (on butter, a filled dot: "🏁 10 years of spending", "reached"; [Milestones](#milestones)) and what happened at its check-ins, each with a dot and a capsule green when it's good news, orange when not, grey otherwise: an earliest age that moved ("⏪ Earliest age moved" or "⏩", "✏️ Plan changed" when you changed the plan, "64 → 63" or "55 again"), a change of the plan or of the app's calculations that didn't move it ("✏️" or "⚙️"), a check-in where no age worked out ("⚠️"), a month you saved more than usual ("💪 Saved more than usual", "9.121 €") and a month markets moved a lot ("📈 Markets rose 3%" or "📉 Markets fell 4%", "−3.100 €"). Last, in ink, "Now" with your money, or "The year's end" for a past year. Keeping the year's plan isn't a row. *All Milestones* beside the title opens every milestone, reached and ahead ([Milestones](#milestones)). Under the line, a year whose check-ins stop early says so ("No check-ins after June: what you held is valued at its prices."), and one with missing prices or rates that those holdings count as zero and the line is dotted there, with *Fill In Past Prices…*. The months, the shares and the ages are hidden in feedback screenshots; amounts hide with the eye.
- **Mac and iPad.** The same page at every width; the tiles fill the grid's slots, four or six to a row.
- Without a check-in, "Your year shows here from your first check-in."

### Where your money went

After *Month by month*, when the year has money in and out recorded: where what came in went ([PROGRESS.md](PROGRESS.md#where-your-money-went)).

- **The period:** the year ("2026 so far"), its latest month ("October"), or, for this year, the last 12 months. One without money in and out recorded isn't offered. The chart and *Spending by category* both follow it.
- **The sentence:** "57.600 € came in. You saved 14.800 € of it, spent 33.000 € and paid 9.800 € in tax." For the year, the numbers are *Your pay*'s.
- **The chart**, left to right: on the Mac and iPad, who paid what came in, and what went into pensions; what came in; what was saved, spent and paid in tax; then what was saved by account group and what was spent by category, largest first, with *Not sorted*, the rest of what was spent. Who paid is named by the income lines, the three largest, then *Other income*; without such lines it's one part, *Into your accounts*. A bar per part, as tall as its amount, and ribbons between them in the color of where the money went. Each bar has its name and amount; on iPhone the last column has only a category's emoji or a group's icon and the amount, and tapping one names it under the chart. More than seven categories fold the smallest into *Other categories*. Groups show only when more than one saved and none took money out, and not with a one-off, which the groups count but nothing came in for.
- **Notes under it**, a line each when they apply: a one-off ("One-offs added 20.000 € to what you saved; they didn't come in as pay."), no lines sorted yet, lines sorted that add up to more than was spent, accounts that couldn't be converted. A flow that can't be drawn (more went out than came in) says so instead of the chart.
- **Spending by category**, a card after it once the period has spending lines: a row for each category, largest first, then *Not sorted*: its emoji on its color, its name (cut with "…" past 16 characters), what it took a month (over a single month, in it) and a bar in its color to the scale of the largest. For a year, "▲ 40 €" or "▼ 70 €", in gray, is the change from the year before, when that year has sorted lines. *Sort 14 Lines* opens the spending lines without a category.
- **A category's page**, a sheet from its row: *A month*, with the year before's; *Of what you spent*, with the total; *Month by month*, a bar for each month and the year before's month as a dashed line; *Where*, the four shops with the most spent (lines that start with the same words) and *Others*; then its lines by month, newest first. A line is in the month of the value that counts it, as in *Money in and out*, so the months add up to the total. A line opens its editor ([A month's lines](#a-months-lines)), so its category can be changed there. *Not sorted* has the lines without a category and no bars.
- **Hidden amounts and feedback.** Amounts hide; the charts' shapes stay. In a feedback screenshot the charts, who paid, the shops, the lines and the names of your own categories are hidden too.

### Spending categories

Categories belong to groups ([IMPORT.md](IMPORT.md#categories)), and these screens show the groups: *Spending by category*, a line's badge, the badges its editor offers and Settings › Categories. When a line has a category inside a group, its editor offers that one too, chosen.

A badge shows a group's emoji and name on its pastel color, with its own ink, as a tile's tint is (`CategoryTint`, `CategoryBadge`). A suggestion's badge is dashed with a question mark until the line is checked. A name longer than 16 characters is cut with "…" on badges and in *Spending by category*. The app's nine groups each have a color; one of your own gets one picked from its ID until you choose one.

### Money in and out, year by year

**Off while a typed value lacks what moved.** While an open savings or investment account in net worth has a typed value after its first that lacks what moved ([ACCOUNTS.md](ACCOUNTS.md#typed-values)), So far shows one card, **Money in and out is off**, in place of the charts by month and *Year by year*, and the year's tiles leave out the pay, spending and tax: "Your savings rate and your money in and out are built on what came in, what went out and what you added. Some values typed for these accounts don't say what moved since the one before, so they're off.", those accounts by name, each opening its page, and "To turn it on, open each account and tap its typed values to add what moved, or set its Values to From imported files and import its statements." Today's *Saved this year* leaves out its savings rate then, and the plan form leaves out "You spent … a month", which stand on the same records.

- **The chosen year's months.** *Savings rate by month* and *Money in and out* go month by month over the year chosen at the top, its year beside their titles ("2026"); this year's run to the latest check-in, and the current month is called "so far": *Savings rate* draws it lighter, *Money in and out* outlines it with a dash. *Year by year* has every year recorded. A year without money in and out says "No money in and out was recorded in 2024." on both cards.
- **Savings rate** (titled *Savings rate by month*). A bar per month: the savings rate over the values of that period. A rate below zero (more was spent than came in) has no bar: a dot in the bars' color on the zero line marks it, the legend adds *Below zero*, and its callout reads the rate. No line over 12 months: they'd reach outside the year. A rate needs something to have come in after tax, so a month has none when nothing came in, less than nothing came in (money in and pension contributions add up to less than zero), or more tax than came in. A month with money in and out but no rate has no bar: a dot in spent's colour at the value axis's bottom edge marks it, the legend adds *No rate*, and its callout says why. A dashed rule at the plan's own savings rate while working: a year's saving as the crossover counts it (the take-home pay of the work phase in force less spending while working), over that pay ("your plan's 28%"), left out without a work phase in force. The value axis fits the rule and the bars, never below zero for a bar, each bar's rate kept within a band around the typical rate of its 12 periods with a rate (those that end at it, or the first 12 while fewer come before it): their median, give or take three times how far their rates typically stray from it (their median distance from it), and at least 50 points either side of it and of zero. A month without a rate takes the band of the last one with a rate before it, or of the first. So a month with almost nothing in, whose rate can be 40.000%, doesn't flatten the others, and a rate that swings from month to month isn't cut. A bar beyond the axis is drawn to its edge with a gap across it, the legend says "Cut at the edge", and the callout and VoiceOver read the real rates.
- **Money in and out**, a card after *Savings rate*. Per month, two bars from zero (Tracker's `MoneyInOutBars`), in the colours of the year's pay tile: what came in, in green, with what went into a pension lighter on top, beside what went out, what was spent in a light orange with the tax in orange on top. The gap between them is what was left over, which the chart doesn't draw: *Savings rate* and the pay tile say it. A month with a tax bill has a tall out bar. A part below zero hangs below the zero line: a tax refund, or what was spent when more was saved than came in. The month not over yet has a dashed outline with "so far" over it, its colours unchanged. In the base currency at each value's date. A value is counted in the period of its date, so after a skipped check-in its month holds two months' money: when the values of the pay account cover more than one and a half months, the period's bars are hatched, the legend says so, and the callout says what they cover ("31 Oct · covers Sep – Oct"). The value axis fits what's typical, not the extremes, so a month with an inheritance or a car doesn't flatten the others: where each period's bars end above and below zero are kept within 2.5 times its typical amount either side of zero, the larger of the medians of what came in before tax and of spent over its 12 periods (as on *Savings rate*), so a rising income moves the limit along. Those medians are of what came in and was spent a month of what each period holds, and a period that holds more after a skipped check-in has its typical amount times the months it holds: a quarter's money after quarterly check-ins isn't cut. A bar beyond the axis is drawn to its edge with a gap across it, the legend says "Cut at the edge", and the callout and VoiceOver read the real amounts. The plan's spending is on the *Spent* tile, not on the chart.
- **Year by year**, after *Money in and out*, titled with "in and out": a row for each calendar year with money in and out recorded, newest first. Each has the year ("2026 so far" for this one), the year's two bars as *Money in and out* draws a month's, thin and across, what came in over what went out (the parts above zero), to the scale of the year that took in or spent the most, and the year's savings rate ("31%", "—" without one). The parts' legend is under the rows. A year with a check-in has a chevron and opens at the top of the page, which scrolls up to it. Under the rows: "The percentage is what you saved of your pay after tax. Tap a year to see it at the top." VoiceOver reads a row as "2025: saved 31% of what came in after tax". The bars and the years are hidden in feedback screenshots.
- **Reading the charts.** The pointer, or a finger touched and held then dragged, reads a period as the History chart's callout does: the month, then its rows. On *Money in and out*: "Came in 5.240 €", "Pension 520 €", "Tax −4.310 €", "Spent −3.000 €", "One-offs 20.000 €" when it had some, then what they add up to, "You saved −1.550 €"; then "Savings rate −107%". On *Savings rate*, the rate with what it's worked out from: "Savings rate 34%" with its "Came in 4.100 €" and "Saved 1.500 €", "Saved from pay" when it had one-offs, which the rate leaves out. A rate reads "–" when there's none, with why under it: "Nothing came in", "Less than nothing came in" or "More tax than came in"; a rate below zero has "Spent more than came in" under it. Rates stay with the eye; amounts hide.
- **Accessibility.** *Savings rate*'s summary says what the bars are, and names the months without a bar: those below zero ("The rate is below zero in Jul 2026, so it has no bar: more was spent than came in."), then those without a rate, each with why ("No rate in Aug 2026 (nothing came in) and Oct 2026 (more tax than came in), so they have no bar."). VoiceOver reads a month below zero's rate on its dot.
- **Not enough data.** Money in and out start at the first check-in that records them, so *Savings rate* and *Money in and out* say where their data starts when the year reaches back before it: "Money in and out is recorded since 30 Jun 2026: 3 months so far." (the date the first counted value is measured from, and the year's months recorded; "6 months recorded." for a year that has ended). A year that ends before it says only that none was recorded. Without any recorded, *Savings rate*, *Money in and out* and *Year by year* fold into one card that says what records them, with *Open Accounts*, and the tiles leave out the pay, spending and tax.
- **Mac and iPad.** The same page, wider: the tiles on the grid of slots, and each chart across the page.
- **Hidden amounts.** Rates, words, ages and the charts' shapes stay. Amounts are placeholders, and the value axis of *Money in and out* switches to relative labels (*Privacy* under [Design system](#design-system)): multiples of what typically came in before tax in a period (the median, so one month with an inheritance doesn't move it).
- **VoiceOver** reads each figure and tile as its title, figure and change, and each chart as a chart with its audio graph and chart details.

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

- **So far.** The milestones a year reached are on its line, *Month by month* ([The year](#the-year)), with *All Milestones* beside its title, a sheet of wide tiles: the next milestone and saving nothing more; *What they mean*, a tile for each kind of milestone the plan has, explained, with the latest of it reached and the next ahead (below); then cards of what's been reached, newest first, and what's ahead, soonest first, each row with its kind's emoji (five of each, *Show All* for the rest). On a year's chart, a filled flag on the line at the check-in or the month end that reached one (in the years before your first check-in too).
- **Today.** The *Next milestone* tile ([Tiles](#tiles)), which opens So far; *All Milestones* shows the same tile, wide. Tinted by the milestone's kind, with its emoji: round amounts butter 💰, years of spending mint 🛋️, shares of what retiring today needs lilac 🧩 (🏖️ for all of it), the crossover peach ⚖️, the coast point sky ⛵. It shows the next milestone's name, its bar and how far there ("80% there"), and when the median future typically reaches it ("mid 2027"); "Almost there" from 95%. The wide tile adds the last one passed and the one after ("Last: 💰 300.000 €, Sep 2026", "Then: 💰 500.000 €"), and when markets took it back since the check-in before, a fainter bar where it was and "81% in August" in place of the last one. Milestones passed at the latest check-in (or at a month end since the check-in before) turn it pink until the next check-in: "🎉 Passed in September" and the name ("2 passed in September" and both), the coast point as its age, then "Next: 💰 400.000 €". Without a next one: "No more before the plan's end."; before the plan has results, it says the milestones show once it's calculated.
- **Plan.** In the chosen chapter, *Along the way, typically*: the milestones the median future reaches in it, each with its flag and when ("400.000 €", "mid 2027").
- **Check-in.** After saving, the *Next milestone* tile, as on Today: pink for the milestones passed since the check-in before, at this one or at a month end between them. A past check-in shows the next one on a card of its own ("⚑ Next: 5 years of spending, 80% there."). The shares of what retiring today needs and the coast point come with the month's answer, and show on So far.
- **The coast age.** On Today, once a calculation or a check-in has worked it out ([PLANNER.md](PLANNER.md#ages-without)): a small tile, ⛵ *Saving nothing more*, the age large and the coast point under it ("The coast point is 67."), sky, and mint once it's at or under the coast point ("Past the coast point, 67."). The *All Milestones* sheet's wide tile says it in full ("If you stopped saving today, you could still retire at 63; the coast point is 67, when your first pension starts."), and so do the plan's key numbers. The coast point is a milestone: the first check-in whose recorded coast age is at or under the age the first pension starts, the first check-in that recorded one included ("Passed the coast point: saving nothing more, you could still retire at 67."). It stays under *Reached* when the age rises again.
- **The widget.** *Next milestone* shows the next one, its bar and when it typically comes ([Widgets](#widgets)).
- **What they mean.** In the *All Milestones* sheet, between saving nothing more and the lists, a wide tile for each kind the plan has, in this order, in the kind's tint with its emoji: its name, what it means and why it matters, then the latest of it reached (a filled flag, "None yet." without one) and the next of it ahead (an outlined flag; "No more before the plan's end." without one, nothing without results). Round amounts are always there: "The money in your plan passing 10.000 €, 15.000 €, 20.000 €, 25.000 € and on, each about a quarter above the last: simple marks of the money growing." (its amounts placeholders while amounts are hidden). Years of spending need the plan's retirement spending: "What you have, counted in years of the 36.000 € a year you plan to spend in retirement." What retiring today needs: "The money in your plan against what retiring today would need. All of it means you could stop now." The crossover needs saving and growth: "From about 380.000 €, a typical year's growth adds as much as you save: from there, markets do more than your saving." The coast point needs a pension, and has nothing ahead: "When you could stop saving and still retire when your first pension starts, at 67." A kind with none on the ladder and none reached is left out.
- **Words.** A round amount is its amount (a placeholder while amounts are hidden; "A round amount" on the lock screen); "10 years of spending" ("Enough for 10 years of the spending you plan for retirement."); "Half of what retiring today needs" ("Halfway to what retiring today needs."), and all of it "All that retiring today needs: you could stop."; "The crossover" ("A typical year now adds more than you save."). Dates ahead are a part of a year, "early", "mid" or "late 2028", since they're the median of many futures.

## Check-in

Once a month: bring each account up to date, by importing its CSV, typing its totals or trades, or typing its value; look at what the month did; save. It opens as a full-screen sheet on iPhone and as the Check-in page on the Mac and iPad, one scrolling page. On iPhone it takes over until it's saved or cancelled: a widget or a link opens nothing while it's unsaved. Once it's saved, the saved page's tiles, a widget or a link close it, then open their place.

```
┌──────────────────────────────────────────┐
│ Cancel    October check-in          Save │
│           31 Oct 2026 ▾                  │
│ 2 of 8 done · saved 984 € so far         │  ← iPhone; on the Mac the two buttons,
│ ✓ Prices updated · Import Files…         │    and the month so far beside the groups
│ MONEY IN AND OUT                         │
│ │ Conto Fineco  Adds up · 16 lines  Open›│ │
│ │ Revolut  Not done                Start›│ │
│ INVESTMENTS                              │
│ │ Directa  1 deposit to add        Check›│ │
│ VALUES YOU TYPE                          │
│ │ Fondo pensione         € [ 24.650 ]   │ │
│ │ Car                    € [ 18.400 ]   │ │
│ │ Loses 15% a year · was 18.630,00 €    │ │
│ │ The 230,00 € it lost is lost value…   │ │
│ OTHER ACCOUNTS                           │
│ │ TFR                        12.300     │ │
│ Net worth          424.261 € ▲ +2.060,84 │  ← pinned to the bottom; on the Mac
│                                          │    "so far", and what moved it under it
└──────────────────────────────────────────┘
```

- **Date.** Defaults to today. In the first days of a month it suggests the end of the previous month (`CheckInDates.suggested(today:lastCheckIn:)`). The title says the month, with the date under it ("October check-in", "31 Oct 2026 ▾"). Tapping the date opens its menu (`CheckInDateMenu`): the suggested date ("End of October, suggested"), today when it's another ("Today: lines after today come next time"), and the latest three saved check-ins, each to edit ("September check-in, saved: edit it"), or to fix when one of its money accounts' months is off ("August check-in, saved: off by 35,05 €"). A calendar under them picks any other day: "Any other day adds a check-in between two you have: your lines stay where they are, and balances are compared there too." Tapping a date picks it; *Done* takes the calendar's, and *Cancel* or closing the panel any other way keeps the date it had. A check-in that isn't a new one says so in a banner: *Editing September's check-in* ("Open any account to change its lines, totals, trades or value. The month after opens at this one's closing balances, so a change here shows up there too: its check says whether it still adds up."), or *A check-in between two you have*, with the two dates, or *A check-in before your first*, with the first's date; each adds that the answer is only recorded at the latest check-in. See [Adding history](#adding-history).

  On iPhone the menu lists four dates, the one picked always among them, and *Another Date…* opens the calendar. The banner is one sentence: "Editing September's check-in. October opens at its balances, so changes carry forward."
- ***Import Files*** opens the import ([Import](#import-mac-first)) in a sheet for the check-in's date: bank statements are read through that date ([IMPORT.md](IMPORT.md#bank-statements)), and broker exports, pension spreadsheets and any other file import as they do anywhere. Each import is written when you tap *Import*, with its own backup, and undone from its Done step or with `retire import --undo`. Import as many files as the month has; the page follows each one.
- **Prices.** Fetched for the date as soon as the check-in opens, and again after each import, for what the accounts hold then (Settings can turn this off). The button beside *Import Files* says their status in a few words ("Prices updated", "Check prices") and opens the price list, read-only: each price, rate and inflation value with its source and time, or why it couldn't be fetched. A price that couldn't be fetched uses the latest one known. An instrument without a price source gets its price on the Instruments screen.
- **On iPhone** one line says how many accounts are done and what was saved so far ("2 of 8 done · saved 984 € so far", or "500 € more went out than came in so far"), with the prices' status and *Import Files…* as links under it; the sections have no footnotes; and the bar at the bottom says "Net worth" and its change alone.
- **Net worth so far**, on the date with the fetched prices, and its change since the previous check-in, in a bar pinned to the bottom, with what moved it under it: "saved 983,69 € · markets +1.307,15 € · lost value −230,00 €". The parts add up to the change: they split it as Saved counts it (`Valuator.savedSplit(of:)`), so a one-off counts as saved and what nothing explains with markets, and *saved* can differ from the month so far's, which counts only the accounts done.
- **The accounts, by what each needs** (Tracker's `Valuator.checkInGroups(on:in:)`, `CheckInGroups`), under how many are done ("2 of 8 accounts done"):
  - **Money in and out:** the cash and savings accounts and tax pots, each with its month up to the check-in's date, as *Money In and Out* lists them ([Your months](#your-months)): *Import CSV…* and *Type Totals…* while it's not done (on iPhone *Start*, which opens the month), else where it stands ("Adds up · 16 lines", "Off by 35,05 €"), opening its lines.
  - **Investments:** the accounts that record trades, each with its month ([A brokerage month](#a-brokerage-month)).
  - **Values you type:** the other open accounts that take typed values (`Account.acceptsTypedValues`: those set to *Typed by you*, and starting estimates), each with the date of its latest value and its balance on the check-in's date in a field, prefilled from that value. After an account's first value, fields under the balance ask what moved since the last one, empty until typed ([ACCOUNTS.md](ACCOUNTS.md#typed-values)): *You added* (*Paid in* for a pension fund or TFR) for an investment, pension, property or other account; *Came in*, *Went out* and *Interest* for savings. Changing a field and pressing Return, or leaving it, saves the value on the check-in's date with its own backup once every field it asks for is filled, as *Update Value* does ([Accounts](#accounts)), which the row's context menu also opens; an amount that can't be read says so under the name, and *Save* names an account whose fields are still empty. Starting estimates, belongings and debts ask for the balance only. A belongings account with a loss of value a year (`depreciation`) and no value on the date has its estimate in the field instead, in the accent with a dashed outline until it's typed over, "Loses 15% a year · was 18.630,00 €" under its name, and "Estimated from 15% a year: type over it if you know better. The 230,00 € it lost is lost value: not spent, not saved." Kept, the estimate isn't saved: its value is estimated between values anyway. It counts as done.
  - **Other accounts:** the rest, valued from their files, with their value; those no file this month covered keep their last values (an account that holds nothing isn't listed), in gray, the date of the last value in the warning color when it's stale. Imported values aren't edited here: a wrong one comes from a file, so fix the file and import it again, or delete the value on the account's page.

  An account is done when its month is ([Your months](#your-months), [A brokerage month](#a-brokerage-month)), or for a typed one when it has a value since the check-in before or an estimate.
- **The month so far** (`CheckInSoFar`), beside the accounts on the Mac and iPad (on iPhone the line above the accounts says what was saved): *Came in* (before tax), *Tax*, *Spent*, *One-offs* when there are some, *Saved*, which they add up to, and the savings rate, as the savings rate counts them from the check-in before ([PROGRESS.md](PROGRESS.md#money-in-and-out)), "Counts only the accounts done so far."; *Things that lost value*, the lost value since the check-in before, "Not spent and not saved: it lowers net worth only."; and *Where the saved money went*, what each account saved, largest first, with their total.
- **Save** writes the fetched prices, FX rates and inflation values (a price you set by hand for the date stays) and records this month's answer. *Cancel* drops the fetched prices; what the imports wrote stays. Nothing is kept on the device: an open check-in is its date and its prices.
- **After saving.** The confirmation shows as soon as the prices are written, titled "October saved", with "31 Oct 2026 · all 8 accounts done · change it later from the check-in's date menu" under it, and *Done* pinned to the bottom. It's the same page as [Today](#today): your date as the hero, net worth and what moved beside it, the tiles under them, without *Next check-in* (a milestone passed since the check-in before turns its tile pink, [Milestones](#milestones)), then the check-in's own tiles, *Lost value* (gray, when something lost value) and *Where the 1.060 € you saved went* (wide: what each account saved, at most six), then *Coming up*. The main plan then runs to record this month's answer (only for the latest check-in: see [Adding history](#adding-history)), and until then a card *Your last Monday at work* takes the hero's place, over the tiles, with its progress ([Calculating](#calculating)), the same as on Ahead, without a Cancel button, and "You can close this now: the answer is recorded when it's ready." Then the hero is Today's answer card ([Today](#today)): your date on the dusk, the age and how sure ("At 62 · in 9 of 10 futures"), and the chip with how the earliest age moved since the check-in before ("A year sooner since September"); tapping it opens the plan. The hero and the tiles open what they open on Today, closing the check-in first. Without a main plan: "Create a plan to see your last Monday at work. Every check-in will then end with it, moved." with *Create a plan*. When there's no answer for the month, the last one ("Last time (31 Aug): 27 March 2051.") and why: "The plan couldn't run this time: …", or "This month's date isn't ready yet. The plan works it out when you open it."

  This is the monthly moment the app is built around: recording the month's answer is what the check-in is for. *Done* can close the confirmation while it runs; the answer is still recorded.
- **On iPhone** the confirmation is the answer, what moved it (your pay and your net worth, as on Today), the next milestone and the savings rate; nothing else. The answer stays the check-in's card, the date before struck through and the new one, also once it's recorded.
- **A past check-in** shows, under "Saved a past check-in (31 Mar 2024). The answer isn't recorded for past dates.", *What moved it*: net worth and its change ("312.480 € ▲ +4.210 €"), a bar each for what you saved and what markets did, what was saved as time ("You saved 1.500 €, about 2½ weeks of expenses. Markets added about 7 more.", see [Today](#today), *Saving as time*), and when markets took 5% or more of net worth, a word of perspective, "Markets took 8%. Months like this are part of the 9 in 10 futures your plan already counts." (`MarketPerspective`). Then the next milestone, on a card of its own: "⚑ Next: 5 years of spending, 80% there."
- **Notes.** Saving schedules the notes again ([Notifications](#notifications)): the month's note is answered, and the next one counts from this check-in.
- ⌘S saves on the Mac and iPad.

## Accounts

- **List.** Grouped: Cash, Investments, Crypto & gold, Pension, Property, Debts. On iPhone (and the iPad in compact width) it opens from Today's *Net worth* row; on the Mac and iPad it's *All Accounts* in the sidebar, and each group's row there is the list of that group alone ([Navigation](#navigation)).

  ```
  Accounts                              ⋯   +
  ╭──────────────────────────────────────╮
  │ Net worth Today's EUR ▾ Last 3 years ▾│
  │ 312.480 €                             │
  │ ▲ +4.210 € in September  ▲ 14% this year
  │ ╱‾‾‾‾‾‾‾‾‾‾‾‾‾‾  net worth            │
  │ ▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇   │
  │ ● Real estate 66%  ● Equity 14%  …    │
  │ Allocation                         ›  │
  ╰──────────────────────────────────────╯
  ╭──────────────────────────────────────╮
  │ CASH                         12.990   │  ← a group: its name and subtotal
  │ Conto deposito  Fineco        8.200 › │
  │ Conto Fineco ◷  Fineco        4.790 › │  ← ◷ stale
  ╰──────────────────────────────────────╯
  ╭──────────────────────────────────────╮
  │ INVESTMENTS                  71.300   │
  │ …                                     │
  ╰──────────────────────────────────────╯
  ╭──────────────────────────────────────╮
  │ CLOSED                            1   │
  │ Old savings  Closed 31 Mar 2025   0 › │
  ╰──────────────────────────────────────╯
  ```

  - **Net worth** heads the list, on one card: net worth today, as Today's *Net worth* row has it, animating when it changes; under it the change at the last check-in ("▲ +4.210 € in September") and this year's ("▲ 14% this year"); a menu of the chart's money, *Today's EUR* or *As recorded* (shown only when the library has inflation values; remembered on the device), and one of its span (the *History* half of the decades chart's, sharing its choice); the chart of net worth over that span, a single line, read by dragging across it. In *Today's EUR*, each month's net worth is turned into today's money with the base currency's inflation index, so the line shows what your money was worth in today's prices; the amounts over the chart stay as recorded, and VoiceOver names the chart "Net worth in today's EUR". It's all or nothing: when the index has no value for a month shown (before its first value, or a gap between two), a line half in today's money would step where the values start, so the chart stays as recorded, the menu shows *As recorded* and is off, and a note under the chart names the months ("Shown as recorded: Mar – May 2024 have no inflation values yet.") with *Fill In Past Prices…*, which fetches the missing index months. Months after the index's latest value use it, since an index is published with a delay. Under it, a strip of what you own by asset class, with its shares as a legend ("Equity 14%"). Not shown while searching.
  - **Allocation.** Under the strip, collapsed at first: horizontal bars with values and percentages; a donut would be harder to read. *Group by* switches the dimension between asset class, account group, currency, institution, and liquid vs locked, and the device remembers it.
    - *Asset class* splits holdings by their instrument's mix and balances by the account's mix, and shows debts as their own bar.
    - *Currency* is where each part is priced; bitcoin in a euro wallet counts as dollars.
    - *Locked* is pension funds, TFR, property and belongings, and the mortgage secured on the property.
  - Each group is a card: its name and subtotal at the top, then all of its accounts. Groups don't collapse.
  - Each row shows the name and the institution on one line, a clock when the value is stale, and the value on the right. When they don't fit beside the value, the institution goes under the name, and a long name wraps; nothing is cut short, and the value stays on one line.
  - **Stale** means the latest value is older than the threshold (45 days by default; Settings › Check-in, [Settings](#settings)). An account that holds nothing (a zero balance, or no cash and no quantity) has nothing to check in, so it's never stale: not in the list, the sidebar, its detail or *Needs attention*.
  - Swipe actions (iPhone): *Close*. The context menu adds *Edit Account…*. Values are typed on the account's page, for an account that takes them.
  - Closed accounts sit under *Closed* at the bottom, a card like a group's with their count at the top.
  - On iPhone the toolbar has *More*, with *Import Files…* and *Instruments*, *New Account* and the eye.
  - On the Mac the cards are a scrolling page; on iPhone and iPad they're a grouped list.
- **Account detail.**
  - **Layout.** Under the account's name, a line with its group and its institution ("Cash, FinecoBank"), or for an account that records trades "Investments, from your trades" (on the Mac, the window's subtitle). Then one card with the value, its change and the chart; then the rest, a card each. On iPhone a trades account's holdings, trades, income and statements are behind a segmented control, one at a time.
  - **In the account's own currency.** The value, its change, the chart and the values list are in the account's currency, which needs no exchange rate: a dollar account in a euro library shows `0,00 US$`. Under the value, its value in the base currency at the day's rate, or "Value in EUR: rate missing".
  - The value and its change since the value before, with the year when it isn't this one: "▼ −123.959,00 US$ since 30 Nov 2021", then its parts (markets, saved, other). A change that shows as zero has no arrow and no sign.
  - A history chart. New-money events are small ticks in a lane along the bottom, pointing up for money added and down for money taken out, coloured by sign, so jumps you caused are distinguishable from market moves; they never stretch the value axis, and the callout gives their amount. The value axis always includes zero, with round ticks that read apart, even for an account that's been at zero. The callout stays inside the chart.
  - A value that can't be worked out (a price missing, or the rate for a position priced in another currency) is a gap in the line, never a zero. A note under the chart says what's missing and when, with *Fill In Past Prices…*: "Some values can't be shown: prices for Gold coins are missing for Mar 2023 – Sep 2025." For an account in another currency, it also says when net worth leaves it out: "Net worth leaves out this account's values for Jun 2018 – Dec 2021: exchange rates for US$ are missing." As on Ahead's chart, a note points out values that use a price more than 31 days old.
  - **Empty accounts.** Once an open account has held nothing for longer than the staleness threshold, it isn't called stale; instead: "This account has been empty since 1 Jan 2022. Close it?" with *Close Account…*, which opens the Close sheet on that day.
  - The list of valuations: date, value, what the kind records, note. Swipe or right-click one to delete it (the confirmation says what that does to what the next value saved). An imported value is read-only: a wrong one is fixed in its file and imported again. Without values: "No values yet. Import a file for this account: a bank statement, a broker's export, or a spreadsheet you keep for it." An account that records trades lists its trades instead: see [Trade history](#trade-history).
  - **Typed values.** An open account that takes typed values ([ACCOUNTS.md](ACCOUNTS.md#typed-values): set to *Typed by you*, or a starting estimate) has *Update Value…* in the toolbar and next to *Close Account…*. It opens a sheet, half height on iPhone: the date (today by default, never after today, nor after the account closed), the balance, prefilled from the last value (*Owed* for a loan or mortgage, typed as what's owed), and the last value with its date. After the account's first value, **Since the last value** asks what moved, each field required and empty until typed, 0 when nothing moved: *You added* (*Paid in* for a pension fund or TFR) for an investment, pension, property or other account, with "What you put in since the last value, less what you took out. The rest of the change is markets. If nothing, type 0."; *Came in*, *Went out* and *Interest* for savings, with "Came in and went out are money from and to outside your accounts, such as pay and bills; moves between your own accounts don't count. If nothing, type 0." Starting estimates, belongings and debts ask for the balance only. A date that already has a value says "There's already a value on this date. Saving replaces it."; a date before the opening date says "Saving moves the opening date from … to …". Save writes it as a `manual` value, with a `typed-value` backup, and waits for the write. When something is missing or can't be saved, it says what at the top of the sheet and scrolls there. Tapping a typed value (double-click or *Edit Value…* on the Mac) opens the same sheet as *Edit Value*, which keeps its note. The list's footer says "Values come from your imports and from Update Value. Tap a typed value to change it, or swipe a wrong one to delete it."; without values, "No values yet. Update the value, or import a file for this account."
  - **What the latest value saved**, on iPhone and iPad, as tiles under the chart ([Tiles](#tiles)), when the latest value knows it: **💰 Saved** (mint: the amount, signed, with the value's month under it, "in September", or "in September: 3.400,00 € in, 2.554,65 € out" when it records money in and out) and, for a savings account whose values record interest, **🌱 Interest** (butter, "in September") beside it; without interest, *Saved* is wide. In the account's currency.
  - A cash or savings account's values show what they record: money in, money out, a savings account's interest, and what moved between your own accounts, the part of the change those don't explain (saved − money in − the one-off + money out; [ACCOUNTS.md](ACCOUNTS.md#moved-between-your-accounts)). On iPhone they're lines under the value ("in 3.400,00 € out 2.554,65 €", "moved −1.150,00 €") in place of what it saved; on the Mac, columns *In*, *Out*, *Interest* (savings) and *Moved* after *Saved*. A value from before money in and out were recorded (an account's first, or an older one) shows what it saved alone. A note under the list says what *moved* means.
  - An info section: kind, institution, country, currency, from what age plans can draw on it ("Plans can draw on it: From 67", or "At any age"), its tax on withdrawals for an asset plans count that has one ("Tax on withdrawals: 15%"), how it's recorded (a balance, or trade history), and whether it's included in net worth and plans. A cash or savings account adds what came in and went out over the last twelve months.
- **Add account.** A sheet:
  1. Pick a kind from a grid of icons.
  2. Enter the name, institution, currency, country and opening date. The opening date is today by default; the hint says "Set it to when you opened the account, to add its history."
  3. **Plans:** whether it counts in net worth and in plans and, for an asset counted in plans, **Available only from an age** with a stepper ("Available from 65"): money plans can't draw on before then, such as a pension fund ([PLANNER.md](PLANNER.md#the-model-in-brief)). A pension fund starts at 65, every other kind at any age, until you change it; the footer says "Money available only from an age, such as a pension fund, can't pay for the years before it." A tax pot starts in neither net worth nor plans, and its footer says "Money you set aside for a tax bill is owed, so net worth and plans leave it out. What you put in counts as tax: what came in is after it, and it isn't spent." Changing the kind changes either default until you set it by hand. The account's editor has the same fields.
  4. **Taxes** (an asset counted in plans): *Tax on withdrawals*, in per cent from 0 to 100, empty by default (`withdrawalTaxRate`): the share of every amount plans take from the account that goes to tax, in place of the tax on investments ([PLANNER.md](PLANNER.md#the-model-in-brief)). The footer says "The share of every amount plans take from this account that goes to tax, in place of the tax on investments, such as for a pension fund taxed when it pays out. Leave it empty for an account taxed only on its gains." Emptying it clears the rate; while plans leave the account out the field is hidden and the rate is kept. Changing the account to a debt drops it, and plans ignore a rate that a debt's file holds. Editing the account shows the same field.
  5. **Loss of value** (belongings): *Loses a year*, in per cent, empty or 0 for none (`depreciation`). Changing the account to another kind drops it. Between its values, its value is estimated from it, and the loss it gives is lost value, neither spent nor saved; the next value imported or typed corrects the estimate, and only the difference is saved ([PROGRESS.md](PROGRESS.md#data-this-needs-from-day-one)). Editing the account shows the same field.
  6. **Values** (every kind but a current account, a credit card or a tax pot): *From imported files* (the default) or *Typed by you*, as in Edit account below. An investment account typed by you is recorded as a balance.
- **Edit account.** The same fields, with the kind as a picker. For every kind but a current account, a credit card or a tax pot it has **Values**: *From imported files* (the default) or *Typed by you* (`values`, [ACCOUNTS.md](ACCOUNTS.md#typed-values)), changeable any time, with a footer that says what a typed value records besides the balance: for savings "Each value you type after the first also asks what came in, what went out and the interest since the last one, so they still count in your year."; for an investment, pension, property or other account "Each value you type after the first also asks what you added since the last one, so the rest of the change counts as markets."; for belongings and debts "Typed values are balances only." An investment account with trades doesn't show it; one without switches to a balance when typed. A starting estimate doesn't show it: it takes typed values until it's closed. Changing the kind to one that doesn't take typed values drops the choice.
- **Close account.** A sheet asks for:
  - the closing date;
  - "Where did the money go?", which sets the successor account;
  - a short explanation: the account keeps its history, stays in every chart up to that date, and leaves check-ins.

  Reopening is one button. Deleting is for mistakes only, sits at the bottom in red, and asks for confirmation.
- **Instruments** (under Library on the Mac and iPad; on iPhone from the accounts list's *More* menu or an account's positions): name, ISIN or ticker, currency, unit, asset mix, and price source. A new instrument's kind sets the unit, asset mix and price source that usually go with it, as the importer proposes them ([IMPORT.md](IMPORT.md)): a fund, an ETF or a stock is equity; a precious metal is gold, in grams, priced from gold-api.com, unless its name says another metal. Each row shows the latest saved price with its date and source, with a small clock when it's older than the staleness threshold. A footer says: "Prices are also fetched at every check-in. Net worth uses the price on or before each check-in's date. Fill In Past Prices fetches those missing for earlier dates."
  - **Update Prices** (toolbar; pull down on iPhone) fetches today's price of every instrument an open account holds that has a price source, the FX rates that value them in the base currency, and the months the library's inflation indices are missing (as a check-in would: an *Inflation* section, "Added Sep 2026." or "No new months published yet."), and saves them for today in one edit. An index value is only added, never replaced. A banner shows the progress, then the outcome; *Details* lists each instrument as updated, unchanged, failed (with the reason) or kept. A failure doesn't stop the others. A price typed in by hand for today is kept, as in the check-in, unless you choose *Update* on its row. Instruments typed in by hand or not held in an open account are skipped; a row's *Update Price* fetches one anyway.
  - **Set Price…** (on a row, or in the editor) types a price in by hand: the date (today by default), the amount, and the currency (the instrument's by default). It's saved as a `manual` price, which *Update Prices* doesn't replace.
  - **Fill In Past Prices…** (toolbar; the overflow menu on iPhone) fills in the past: every date a position is valued on without a price for that day (each value, and the month ends it carries over to in months without one of its own), the exchange rates those dates need, and the missing inflation months.
    - A sheet lists what's missing: each instrument with where it comes from, its date range and count ("Gold coins · gold-api.com · XAU · Oct 2015 – Sep 2026 · 132 dates"), then the rates and inflation, then **To type in**: instruments without a price source.
    - **Fill In** fetches with a progress bar: each instrument's whole range is one request, then one per currency and index ([PLAN.md](PLAN.md#prices-and-fx)). Metals' past prices come from their futures on Yahoo Finance (`GC=F` for gold), within about 1% of spot; crypto from Yahoo's pairs (`BTC-EUR`).
    - Then each line shows how many dates it got and from where: "12 of 12 · Yahoo Finance · GC=F (history)", or "gold-api.com · XAU back to Sep 2026, Yahoo Finance · GC=F (history) before". What's left is listed with its dates and the reason, never skipped: *Set Price…* opens on one of its dates, and *Choose a Price Source* (or *Change Price Source*) opens the instrument's editor; *Check Again* fills in again after that.
    - The records are saved in one edit into their month files, after a `fill-history` backup. Nothing already saved is replaced: not a price typed in, not one from an import, not one fetched before.
  - The editor's *Test price fetch* saves nothing by itself. For an instrument that exists, a successful test offers *Save price*; a new instrument's tested price is saved with the instrument. The symbol's placeholder follows the source: "Yahoo ticker, e.g. VWCE.DE", or for crypto the pair in the instrument's currency, "BTC-EUR".
  - **Find…** (next to the symbol, or *Find on Yahoo Finance…* for an instrument typed in by hand) searches Yahoo Finance by the ISIN, else the ticker, else the name, which can be changed before searching again. Each listing shows its symbol, name, exchange, kind and currency ("XETRA · ETF · EUR"); the first in the instrument's currency is marked *Best match*. Choosing one sets the price source to Yahoo Finance with its symbol, and *Test Price Fetch* tries it. Only what's searched for leaves the device. A listing's currency is Yahoo Finance's when the search gives one, else that of an exchange where nearly everything trades in one currency (XETRA and Milan in EUR, New York in USD); London, which lists in several, has none (`SymbolCandidate.likelyCurrency`).

## Adding history

Accounts added in the app open on the day they're added, unless you set an earlier opening date. Their past values come from files, or for an account whose values you type, from *Update Value…* on an earlier date ([ACCOUNTS.md](ACCOUNTS.md#typed-values)), which moves the opening date back when it's before it.

- **Import.** For existing accounts, the import's *Accounts* step links the names in the file to them, and the profile remembers the match. Values from before an account's opening date propose to open it on the first of them, applied unless you reject it ([IMPORT.md](IMPORT.md#matching-accounts-and-instruments)).
- **A past check-in.** Pick an earlier date in the check-in's date panel: its import reads statements through that date, and its prices are fetched for it. Yahoo Finance (crypto too, through its pairs such as `BTC-EUR`) and Frankfurter (ECB) have history. gold-api.com only has today's price, so a metal's price comes from its futures on Yahoo Finance, and the price list says so: "Yahoo Finance · GC=F (history)". Values saved after the date stay as they are, and a banner says it's a past check-in: between two you have, or before your first. What a date is, is worked out when the check-in begins on it, so the values it saves there don't make it an edited one.

**Past prices.** Whichever way history arrives, its positions only have the prices it brought: a spreadsheet's price columns, what a past check-in fetched. Gold bought years ago would otherwise stay at its purchase price in every month since. *Fill In Past Prices…* fetches the rest ([Instruments](#accounts)); the import's Done step offers it ("12 past values have no price for XAU"), and so does a note under a chart that uses old prices.

**Saved after an inserted value.** What a value saved is worked out from the value before it, except on an account that asks for it (pension funds, TFR, property, other), where it's recorded. So when a value is added before another one of the same account, or one is corrected, moved or deleted, what the next value saved follows, and a recorded one stays. Money in and out ([PROGRESS.md](PROGRESS.md#money-in-and-out)) stay as they are: the confirmation for deleting a value asks to check them on the value after it. An import adds values the same way, and undoing it puts them back ([IMPORT.md](IMPORT.md#preview-conflicts-and-undo)).

**Answers and baselines are only recorded for the latest check-in.** The plan runs on today's data, so re-running it for a past date would record a made-up answer for a past check-in and a made-up January plan for its year. A check-in dated before the library's latest one records neither, and its confirmation says: "Saved a past check-in (31 Mar 2024). The answer isn't recorded for past dates."

## Your months

*Money In and Out* (the sidebar's Library, and the accounts' *More* menu on iPhone) checks the money that went through your cash and savings accounts and tax pots, a month at a time: one import per account per month (IMPORT.md, "Your months"). A check-in is the month's end; the check-in still to come is on top, then the past ones, newest first, six of them before *Show Older Months*.

```
October 2026                                   2 of 3 to do
  Conto corrente     Not done · opens at 4.210,55   Type Totals…  Import CSV…
  Conto deposito     Off by 35,05 €                                    Fix ›
  Tax pot            Adds up · 4 lines                                Open ›
September 2026                                     All done
  Came in 3.400 €    Spent 1.312 €    Saved 2.088 €
  …
```

- A month opens at the closing balance of the month before. It's **done** when its lines add up to the bank's balance and every line is checked, when its totals were typed, or when it has a balance alone.
- A month not done offers **Import CSV…** and **Type Totals…**. The month still to come, whose check-in is after today, can only import: its balance goes in at the check-in, so nothing is dated after today. Its *Type Totals…* is dimmed and says when it opens ("Opens on 30 Nov, when the month is over. To type them sooner, start the check-in today."). Any other opens **its lines**, also a past month: fixing one changes what it saved, and the months after it follow, since each opens at the balance before it.
- A past month shows what came in, was spent and was saved over it, as the savings rate counts them.
- **On iPhone** there's no introduction, and each row ends in one word: *Start*, *Fix*, *Check* or *Open*. *Start* opens the month, which asks how to fill it in: "Opens at 412,30 €. How do you want to fill in October?", with a card for *Import CSV* ("Your bank's export for the month. Every line is kept, to check one by one.") and one for *Type Totals* ("Four numbers from your bank's app, when there's no CSV."), dimmed for the month still to come, with when it opens. Only the newest check-in shows its months; the ones before it are a row each under *Earlier* ("September 2026 · All done · saved 1.346 €", "1 of 5 to do"), which opens that check-in's months.
- **Add Past Statements…** in the toolbar opens the import with as many CSVs as you have ([Add past statements](#add-past-statements)).

### Import CSV

The bank's CSV for one account's month, read as a statement of that account through the check-in's date, in a sheet: the file, the account, how it's read (*Change How It's Read…* opens the import's reading sheet), the balance before its first line when the file has no balances, and anything that stops it. *Import* writes its lines and values as the Import page would ([Import](#import-mac-first)), then *Continue to the Lines* opens the month's lines.

### Typed totals

*Type Totals…* is for a month without a CSV, under "Revolut · October · opens at 412,30 €": four numbers from the bank's app, what came in, what was spent, the tax paid, and the bank's balance. The rest moved between your accounts, and the sheet shows it as one line ("The rest moved between your accounts +300,00 €"): it's neither income nor spending. *Save* keeps the balance, what came in, the spending and the tax.

### A month's lines

One account's month: its lines in date order, each with the bank's text and its amount, then its date and what it is (a chip: Income, Spending, Tax, Moved to *account*, One-off, Interest for an account that records it, Not counted): "3 Oct · Moved to Directa?". A suggestion's chip is dashed, with a question mark, until it's checked. A spending line with a category has its badge beside the chip ([Spending categories](#spending-categories)). Filters: All, To Check, Not Sorted (spending without a category), Spending, Moved, Removed.

On iPhone the screen is one column: a banner saying whether it adds up, the filters *All*, *To Check* and *Not Sorted*, the lines (two lines each, without notes), then *Does it add up?* with the bank's balance and the months after it. *Add Line* is the + in the toolbar and *Import CSV…* is in its menu; the one button at the bottom is *Accept N Suggestions*, while there are any. A month whose totals were typed shows them instead of lines, with *Change Totals…*.

- **Does it add up?** The opening balance, plus money in, less money out, is the closing balance the lines lead to; beside it the bank's balance on the check-in's date, which can be typed. A month that doesn't add up says by how much: a line is missing, listed twice, or a balance was typed wrong. When it's off by exactly one payment that two imports may have written differently, it offers *Check a Payment That May Be in Twice…* ([Changed on two devices](#changed-on-two-devices)).
- **A line** opens its editor, beside the lines on the Mac and iPad and as a sheet on iPhone: buttons for what it is; for money moved, to which of your accounts (it's saved right away, not spent); for spending, its category, chosen from the badges of the visible categories (the line's own too, even when hidden; tapping the chosen one again clears it), or *New…*, which asks for a name and an emoji, adds the category to the library at once and chooses it; *The same for the other N lines* from the same words this month, and *Remember it* for the next statements (a rule in the account's import profile, when it has one), on iPhone only for money moved; a note; *Remove Line* for one listed twice, or *Restore Line*; and *Confirm*, which checks it.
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

Years of statements at once: *Add Past Statements…* on *Money In and Out* opens the import's *Files* step, with every account's files listed and their accounts found ([Import](#import-mac-first)). When the files reach back before the library's first check-in, a card under *Between these files* (a section on iPhone), "Before your first check-in (Jan 2024 – Jan 2026)", asks "How often should past check-ins be added?": *Monthly*, *Quarterly* or *Once per File* ([IMPORT.md](IMPORT.md#values)); on iPhone it's one row, "Past check-ins  Quarterly ›", with the three behind it. A past check-in records your balances on its day. Under it, what the choice adds: "25 past check-ins, with balances from the files. Your history shows every month, and a missing line is easy to find."; "8 past check-ins: one at each quarter end, and at the end of each file. A third of the checking, and a missing line shows up within 3 months."; or "3 past check-ins: one at the end of each file. The least checking, but a missing line can only be traced to the whole file." Each file's last month end always gets one, so the next file follows on from it. Then a row for each check-in added ("Mar 2025 · 58 lines · off by 12,40 €", "adds up", "no balance before to check" for an account's first value, or "No lines") and how many add up ("7 of 8 add up; Jun 2025 is off by 12,40 €."), as importing would leave them. Under *After your first check-in*, the library's check-ins the files reach: "Feb 2026 – Sep 2026: your 8 check-ins stay as they are. The lines fill in what came in and went out between them.", and how many of them add up. Then the check-ins the files add there, on days without one (month ends, and a file's own last day): "Mar 2026 – Jun 2026: 2 new check-ins, with balances from the files.", with a row each, as before the first. Each added date then has its months, as any check-in does.

## Trade history

A brokerage, crypto or metals account records its **trades** ([TRADES.md](TRADES.md)): its holdings, average cost, cash, realised gains and income follow from them. Its trades come from the broker's exports ([IMPORT.md](IMPORT.md#broker-transactions)), or are typed on its month ([A brokerage month](#a-brokerage-month)); the app doesn't edit one. New accounts of those kinds record trades; nothing switches an account back to a balance.

**Account detail** of an account that records trades, top to bottom:

```
┌──────────────────────────────────────────┐
│ Directa                               ✎  │
│ 57.410,35 €   ▲ 1.318,92 since 31 Aug    │
│ ┌ history chart, deposits as ticks ────┐ │
│ ⚠︎ VWCE differs from the statement       │
│   The statement on 30 Sep shows 424,5    │
│   VWCE; your trades give 414,5. Import   │
│   the missing trade, …                   │
│ HOLDINGS                                 │
│ Vanguard FTSE All-World      57.098,25 € │
│   412,5 sh × 138,42 € 99% of the account │
│   Average cost 116,85 € ▲ 8.898 € +18,5% │
│ Cash                           312,10 €  │
│ Total                       57.410,35 €  │
│ TRADES                                   │
│                       20 trades Filter ▾ │
│ AUGUST 2026                              │
│ ⊕ Buy 10 VWCE                −1.352,50 € │
│   12 Aug 2026 · at 134,75 €              │
│ ↓ Deposit                      +200,60 € │
│   4 Aug 2026                             │
│ JULY 2026                                │
│ ⊖ Sell 8,5 VWCE              +1.162,80 € │
│   14 Jul 2026 · at 144,56 € gain +234,42 │
│ …                                        │
│ INCOME & GAINS                           │
│ 2026   Realised gains · Dividends ·      │
│        Interest · Fees · Taxes · Net     │
│ STATEMENTS                               │
│ 30 Sep 2026                cash 312,10 € │
│               not in the trades +11,30 € │
│ …                                        │
│ DETAILS · …                              │
└──────────────────────────────────────────┘
```

- **Holdings**: per instrument, the quantity, price, average cost (*costo medio*: what was paid per unit, fees included), value and unrealised gain; then the cash and the unrealised gain of them all. On iPhone each position is two lines: the name, wrapping when it's long, and the value; "412,5 sh at 138,42 €, paid 116,85 € each" and the gain ("▲ +8.898 €"), the gain under it when they don't fit. On the Mac, a grid with those columns, its share of the account and the total; a long name wraps in its column.
- **Trades**: grouped by month, newest first; each row shows the type's icon, what it was ("Buy 0,10383916 BTC") over its date, price and note ("1 Oct 2025 · at 101.437,76 €", the price in its own currency), and on the other side the cash it moved, with a sale's realised gain. A trade paid from outside the account shows what was paid or received, marked "paid from outside" (a sale: "proceeds paid out"); on the Mac the mark leads its note. At the largest text sizes the amount goes under the description. *Filter* shows one instrument or one type. Swipe or long-press a trade to delete it (the confirmation says what deleting brings in, e.g. a later sale now selling more than is held). On the Mac, a table (date, type, instrument, quantity, price, amount, note) as long as its trades, which scrolls with the page: right-click deletes.
- **Income & gains**, by year: realised gains, dividends, interest, fees and taxes, and the net; a sale whose cost is unknown is left out and said so. In the account's currency.
- **What needs a look**, as banners with the fix: a trade missing a price or amount, a sale of more than was held, an opening without cost, a missing exchange rate, a trade outside the account's dates, a value with a balance (which isn't used), and a statement that differs from the trades ("The statement on 30 Jun shows 12 VWCE; your trades give 10. Import the missing trade."). The fix is in the file: correct it and import it again, or delete the trade. A trade outside the account's dates offers *Edit Account…*. Today's *Needs attention* points to an account with any of these ("Directa: 2 problems with trades").
- **Statements**, in place of the values at check-ins: the values that record a broker statement, newest first. The account's other values only follow the trades, so they aren't listed. A statement is a value whose cash differs from what the trades give on its day ("cash 312,10 €", and "not in the trades +11,30 €", which counts as money added or taken out), or one that lists positions ("1 position listed, 1 differs from the trades"; [Reconciliation](TRADES.md#reconciliation)). An import of a broker statement records one. Swipe one to delete it; on the Mac, a table (date, cash, not in the trades, positions, note), where right-click deletes. Without any, the section isn't shown. The history chart, the header's change and the new-money ticks come from the Valuator (deposits and transfers on their own dates).

## Ahead

The plan. Its name is its menu (Base case ▾: the plans, then New Plan, Duplicate, Rename…, Set as Main Plan, then what every chapter shares, *Assumptions…*, *Target Mix…* and *Flexible Spending…*, then *Export Calculations…* under how the results shown were calculated, "Calculated at 09:41 with 2.000 runs" or "Not calculated yet", and Delete…, whose confirmation says "The dates it worked out at your check-ins stay in the library."). Then one page: your last Monday with the plan's chart to its end, What if, the key numbers, and your life ahead. On iPhone "Ahead" is the navigation bar's large title, as Today's is, and the bar holds the plan menu and the eye. On the Mac and iPad a header row holds "Ahead", the plan menu under it and how the results were calculated; the toolbar has *Calculate* (*Recalculate* once there are results) and the eye. *New Plan*, *Duplicate*, moving the levers, *Save as a New Plan…* and *Export Calculations…* come with [Plus](#plus); without it they open the paywall.

### Calculating

A plan calculates on its own, in the background. Ahead runs it 600 ms after the plan or the library last changed, when its results are missing or no longer fit, so a burst of edits runs once. Today runs the main plan when it has no results or they no longer fit, A check-in runs it to record the month's answer, and What if's levers run their what-if as they come to rest ([The plan](#the-plan)), and an edit sheet works out *With this change*. *Recalculate* (⌘R, and *Calculate* or *Recalculate* in the toolbar on the Mac and iPad) runs it on request. A plan whose last run failed isn't tried again on its own: it says why, with *Try Again*. Choosing another age under *If you stopped at another age* runs nothing either: its charts show at once when they were calculated before, else after *Recalculate*. Each plan keeps its own results, levers and chosen age while you switch between plans.

**Results are kept on the device.** Each plan's latest results (not a what-if's, nor another age's) are kept on this device, outside the library, so they show again the next time the app opens, without waiting: up to date when the plan and your accounts and prices are as they were, else dimmed until the plan has run again. They don't sync: each device keeps the results it calculated, and the library holds only what a check-in records (its answer, and the year's baseline). Results up to date with your accounts and prices are the latest answer, whatever date the plan starts from. When they're not up to date because the library changed, and the other device recorded an answer at a check-in they didn't see (one after the latest check-in when they were calculated), Today, So far and the widgets show that answer instead, until the plan is calculated again. An answer recorded at a check-in they saw doesn't: after a trade or an edited account they stay the answer until new results replace them. The plan menu says when they were calculated: "Calculated at 14:05 with 2.000 runs", with the day when it isn't today ("Calculated on 3 Oct at 14:05 …") and the year when it isn't this one. Results of an older version of the app's calculations aren't shown, nor results in another base currency than the library's (after it changed), and the system may clear the kept results when space runs low; the plan is then calculated again.

- **Before the first calculation.** The date header shows the answer recorded at the last check-in, while the plan runs; with nothing recorded, "Working out your date…", or "Your date shows here once the plan is calculated." when it can't run yet.
- **Not up to date.** Results that no longer fit the plan or your data (the plan was edited, a rename aside; your accounts or prices changed; a lever moved) stay on screen, the date dimmed, until the run on its way replaces them. There's no banner. Results calculated before for exactly the current inputs, e.g. after changing an input back, show again at once, without a run.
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
  - The same view shows on iPhone and Mac, and in the check-in's confirmation. Today's answer says "Updating 29%" meanwhile. A what-if's run shows only the levers' spinner.

### The plan

The plan reads as a life ([PLANNER.md](PLANNER.md#chapters)): your last Monday first, with the chart of your money to the plan's end, then *Your life ahead*: the **chapters** and what changes along the way, down one line, with when you stop working on it. A chapter starts in the year the work you do changes, work stops, the first pension is paid, or retirement spending moves to another phase; everything else (another pension, a contribution, an event, a change of the target mix) belongs to the chapter it starts or happens in.

On iPhone:

```
┌──────────────────────────────────────────┐
│ Ahead                        Base case ▾ │
│ ╭──────────────────────────────────────╮ │
│ │ Your last Monday                     │ │
│ │ At 63, 27 March 2051                 │ │
│ │ In 9 of 10 futures your money lasts  │ │
│ │ to 95.                               │ │
│ │ ━ Typical  ▇ Half of futures  ░ 8 in 10│
│ │        ┃Now, 38    ┃27 Mar 2051, at 63 │
│ │  ▁▂▃▄▅▆●━━━━▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒   500k │ │
│ │ 30    40    50    60    70    80  90 │ │
│ │ [ What if… ]  [ 21.572 € ahead › ]   │ │
│ ╰──────────────────────────────────────╯ │
│ ╭ 🛍️ You could… ─╮╭ ⛵ Saving nothing… ─╮ │
│ ╰─────────────────╯╰───────────────────╯ │
│ Your life ahead                     Add  │
│ ● ╭ ① Employee            now to 41 › ╮ │
│ │ │ 4.200 € take-home, 3.000 € spent,  │ │
│ │ │ 1.200 € saved a month    Today 180k│ │
│ │ ╰────────────────────────────────────╯ │
│ · ╭ State pension   From 67  1.100 € › ╮ │
│ │ ╰────────────────────────────────────╯ │
│ ◉ ╭ You stop working                   ╮ │
│ │ │ At 63, 27 March 2051               │ │
│ │ │ 820.000 €, typically               │ │
│ │ │ ‹ 62: 8 in 10      64: 10 in 10 ›  │ │
│ │ ╰────────────────────────────────────╯ │
│ ● ╭ ③ Pensions                  67 on › ╮ │
│ │ ╰────────────────────────────────────╯ │
│ ○ ╭ 95 · The plan's end                ╮ │
│   │ 350.000 € left, typically.         │ │
│   ╰────────────────────────────────────╯ │
└──────────────────────────────────────────┘
```

On the Mac and iPad it's the same page, wider: the header row; your last Monday's card with the levers beside it (What if, below), or under it when the page is too narrow for both; the chart on a card of its own, "Your money to 95", with its legend beside the title; *Your life ahead* on the same line, with what changes in a chapter beside it; and the tiles on the grid of slots ([Tiles](#tiles)).

- **Your last Monday.** A card: "Your last Monday" ("Your last Monday, with the levers" in the accent once a lever has moved, with a chip for how far they moved it: "10 months sooner", "A year later", "Same date"), then the age and date large ("At 63, 27 March 2051"; "You could stop today" or "Not yet" without a date; "No age works out in 9 of 10 futures yet. Try What if." under it), and how sure: "In 9 of 10 futures your money lasts to 95." On the Mac and iPad it adds how sure stopping at the plan's own age is ("Stop at 55: 4 in 10.") when that isn't the earliest age. The date dims while the results are being recalculated or no longer fit. Before the first calculation it's the answer recorded at the last check-in. A calculation's progress shows under it ([Calculating](#calculating)). On iPhone the card holds the chart (below), then *What if…*, which opens What if, and how far ahead of what you planned in January you are ("21.572 € ahead ›", "… behind ›" in orange), which opens So far; on the Mac and iPad only the latter ("21.572 € ahead of January").
  - What stops the plan from answering (it can't run, a change wasn't saved) shows above it as a banner, with *Try Again* after a failed run; what it assumed that you may want to change shows under it, quietly, a line each with the way to fix it: "TFR counts as cash: it has no mix of investments set. *Set one…*", which opens the account (two at most; the rest with the inputs they concern).
  - **Feedback screenshots** hide the date, the age, the futures and the levers' values; amounts are amounts.
- **The chart** (`DecadesChart`): your records to now, then the plan's futures to its end, across your ages. Its legend, one row: *Typical* (the median, a blue line), *Half of futures* (the 25–75% band) and *8 in 10* (the 10–90% band), and, once a lever has moved, *With the levers* in place of *Typical* and *As it is*, the plan as it is, dashed. Above the chart on iPhone, beside the title on the Mac and iPad.
  - Your money to now in ink, then the futures from now: the typical one as a blue line, half of them in the darker band and 8 in 10 in the lighter one. The value axis fits the past and the typical future, its top about a tenth above the higher of them, so the typical line stays readable however far the luckiest futures grow; the bands may run off the top, cut at the edge. The gridlines' amounts are at the left (multiples of today's value while amounts are hidden).
  - A rule at *Now* ("Now, 38"), and one at the day you stop, with your last Monday (the last one on or before that day) and your age in a blue label ("27 Mar 2051, at 63").
  - Your ages along the bottom (every 1, 2, 5, 10 or 20 years, as many as fit; years without a birth date), and the plan's chapters as a band under them, each in its colour and named where its name fits.
  - The past reaches back as far as the accounts' time span (*History* in the accounts list's chart).
  - **The past is in the plan's money.** The futures are in today's money (the money of the latest check-in), so the past is too: each month turned with the base currency's inflation index, as the accounts list's chart in *Today's EUR*. When the index misses a month shown, the whole past is as recorded instead, with a note ("Your past is as recorded, not in today's money like the futures: Mar – May 2024 have no inflation values yet.") and *Fill In Past Prices…*. Without any inflation values, the past is as recorded.
  - **The past shows the money in the plan.** The projection is of what the plan counts (e.g. without your home and its mortgage), so the past covers the same accounts, through the latest check-in, where the plan starts, and its total meets the projection's median there. The alternatives mislead: net worth up to today and then a projection of less would look like a fall at today, and carrying the home on at its last value would invent a forecast the plan doesn't make.
  - **Reading it.** The pointer, or a finger touched and held then dragged, reads the money there: a rule, a dot and a callout with the date and your age, then your value, or over the futures the median as the headline with *Top 10%* and *Bottom 10%*. The callout's amounts are short: below 1.000.000 in full (`300.000 €`), from there in millions with three significant digits (`1,00M €`, `12,3M €`), and from 1.000.000.000 in billions the same way (`1,00B €`). VoiceOver reads the chart with its audio graph and chart details, and the full amounts.
  - **Old prices.** When a value in the chart uses a price more than 31 days older than its date, a note under it says so: "10 values in the chart use a price more than 31 days older than their date (Gold coins)." with *Fill In Past Prices…* (see [Instruments](#accounts)).
  - **Partial totals.** Where a total misses something (a price or an exchange rate, or an account with no value yet), the line is dashed and grey there, and a note under the chart says what and when, with *Fill In Past Prices…* when some of it is prices or rates.
  - Once a lever has moved, the chart is the what-if's, and the plan as it is shows as a dashed line in the taxes' colour.
- **What if.** Three levers, each with its name and value over its slider and what the plan says under it: **Stop working at** ("55", or "As early as you can" while the plan retires as early as it can; "As planned: at 60."), **Take-home pay, while working** (a change a month on top of the pay of each working chapter that hasn't ended before the plan starts, "+300 €", or "As planned"; "As planned: 4.200 €, then 3.500 € a month."; "Set take-home pay in a working chapter to move it." without pay) and **Spend a month, retired** ("3.000 €"; "As planned: 3.000 € a month in every retired chapter."). Pay and spending move 50 a month at a time (`PlanWhatIfModel`). On iPhone *What if…* opens them in a sheet: *The main levers* on a card, then *With these levers* (see *With this change*; "Move a lever to see what it does to your date." before one moves), with *Reset* and *Done* in its bar; *Done* keeps the levers where they are, so the page shows their date, chart and tiles until they're reset. On the Mac and iPad they're a card beside your last Monday, "What if" with "Move a lever and the chart follows.", *Reset* and a spinner while the date updates; the page's chart and tiles follow the levers.
  - The what-if runs 350 ms after the last move: a first pass with fewer runs, then all 2,000, with the same random draws. A position calculated before shows again at once.
  - After a move: **Apply to Base case** writes the levers into the plan ("Apply writes the levers into the chapters: the pay into each working chapter, the spending into each retired one.") and resets them; **Save as a New Plan…** asks for a name ("Save as a new plan": "A new plan with the levers where they are. This plan stays as it was."; left empty, "Base case, changed", made unique), and the new plan opens. Without Plus the levers are greyed, with *Move the Levers…*, which opens the paywall.
- **With this change.** Every sheet that changes the plan (work, a pension, other income, a contribution, an event, spending, the target mix) has, after its form, *With this change*: your last Monday with the change, large, with a chip for how far it moves it ("10 months sooner", "A year later", "Same date") and "Was 27 March 2051, at 63."; the plan's chart with the change, the plan as it is dashed under it (*As it is*); and four small tiles, each with how it moved in a capsule, green when it's good news, orange when not: **How sure** ("9 in 10", "▲ from 8 in 10", against the plan as it is at the same age), **Saved a month** (while working), **You could spend** (a month, retired) and **Money left at the end** ("at 95, typically"). It's worked out as you type: what the engine kept for the copy shows at once, else, once the form rests for 250 ms, a quick estimate, then every run; meanwhile the last figures dim (before any, the plan as it is dims, with "Working out what it does…"). Before a change it shows the plan as it is, so the chart is there when you start typing: its date with "Change something above to see what it does to your date.", its chart (*Typical*) and its tiles, without capsules. The sheet's confirm button reads *Apply*, and *Save as a New Plan…* under the preview saves the plan with the change as another plan instead (with Plus). The preview's runs are the sheet's own: they don't replace the plan's results or show a calculation's progress, and the engine keeps them like any run, so applying the change shows its results at once.
- **Results as tiles.** Once there are results, tiles after your last Monday ([Tiles](#tiles)), at every width: **🛍️ Spending you can afford** (butter: "2.350 €", "a month from 55, in 9 of 10 futures": the engine's solver for the highest spending that still meets your confidence level, from the age the chapters are cut at); **⛵ If you stopped saving now** (the age you could still stop at if you saved nothing more, "earliest age to stop", as So far has it; [PLANNER.md](PLANNER.md#ages-without)) over **🐢 Saving as much as last year** (the age at your pace of the last 12 months, "earliest age to stop"), half tiles, or saving nothing more small without a pace; **🧮 Needed to retire today** (what retiring today would need, [PLANNER.md](PLANNER.md#assets-needed-to-retire-today), or "At most what's locked away" when retiring today works even with the money you can draw emptied), with a bar for how much of it you have ("You have 64% of it"); **🏁 Money left at the end** ("at 95, typically") over **🧾 Taxes from now to the end** ("in total, typically"), half tiles; and across the row **🎯 If you stopped at another age**: "How many of 10 futures keep your money lasting to 95.", a bar for each of up to 11 ages around the earliest age, as tall as the futures it lasts in, the earliest age's in the accent and the age the chapters are cut at outlined, a dotted rule at your confidence level, the ages under them, and the answer in words ("Stop at 63: 9 in 10. Stop at 60: 6 in 10."). Tapping a bar cuts the chapters at that age ("Chapters for stopping at 57 · 6 in 10", with *Plan's age* to go back). In today's money, in the library's base currency; the rest is in *Export Calculations…*.
- **Your life ahead**, with *Add* (a work phase, a pension, other income, a contribution, an event, a later phase of spending or a change of mix, each in the chapter it starts in) and "The chapters and what changes along the way, in order. Tap one to change it; the chart redraws." Then one line down the left, a dot for each stop: the chapter's colour for a chapter, a small dot for its changes, the accent for when you stop, a ring at the end. On the Mac and iPad the line stays, in two columns: a chapter, *You stop working* and the plan's end on the left, what changes in a chapter beside it on the right, sharing the chapter's dot; a page too narrow for both has one column, as on iPhone.
  - **A chapter** is a card: its number, white in a circle of the colour of its kind of life (grey while working or between jobs, orange for the bridge before the pensions, violet with them, a lighter violet for a later phase of spending), its name ("Employee", "Not working", "Bridge", "Retired" when no pension is ever paid, "Pension" or "Pensions", "Slowing down" or "Spending more" for a later phase), its ages with a chevron ("now to 41", "41 to 55", "67 on"), its month's money in words ("4.200 € take-home, 3.000 € spent, 1.200 € saved a month", "3.000 € a month from your savings", "1.900 € from pensions, 1.100 € from savings"), its one-offs ("New car 2031, 25.000 €"), and the money typically there as it starts ("Today" for the first, "At 41, typically"). It opens the chapter's sheet (below).
  - **What changes in it** follows the chapter on a card of its own, a row each, as its settings are: other income, contributions, one-offs, later spending and changes of the target mix, each opening its sheet. Work and pensions aren't rows: the sheet of the chapter they start in lists them (work and the first pension paid in retirement start a chapter of their own).
  - **You stop working**, before the first retired chapter: "At 63, 27 March 2051", your last Monday as the chart's label gives it (the year without a day before the plan is calculated), the money typically there then, where 8 in 10 futures are ("8 in 10 futures: 600.000 € to 1,1M €"), and a stepper on the line, "‹ 62: 8 in 10" and "64: 10 in 10 ›", which sets the plan's own age a year sooner or later (the lever's, within its range, while it has moved; an age chosen on *If you stopped at another age* gives way to the plan's). Tapping the card opens when work stops in its small editor.
  - **The plan's end**: "95 · The plan's end", "350.000 € left, typically. Runs out first in 1 of 10 futures.", opening the end age's small editor.
- **A chapter's sheet**, titled with its name and "41 to 55, 2029 to 2043", with *Done*. The chosen chapter follows its first year, so the sheet stays put while an edit moves the chapters. Each value has one place where it changes. First its settings, then its words:
  - **In this chapter** ("A month, in today's EUR"): every input that starts in the chapter, once, as a row with its name and its value, each on one line, and a chevron: when work stops ("As early as you can"), spending while working or in retirement and flexible spending ("Never below 80%", "Off"), a later phase of spending ("Spending from 75"), take-home pay, pensions, other income, contributions ("Into Fondo pensione", or a one-off's amount), events ("2031, −25.000 €"), the target mix and its changes with age ("Your savings from 60", "60% in shares") and the plan's end in the last chapter; "Nothing starts in this chapter." without any. VoiceOver adds each row's details ("At 54, in 2042", "From 67, after tax"). When work stops and the plan's end open their small editor (a popover pointing at the row on the Mac and iPad, a sheet on iPhone): its stepper or switch, applied as you change it. Spending (while working, in retirement, flexible, and each later phase) and an item open a sheet, the target mix its own. A sheet has a grouped form with an inline title, then *With this change*, and *Cancel* and *Apply*: it edits a copy, which *Apply* writes into the plan, and while it has changes, swiping it down does nothing. An input's problems show on its row. Under the rows, what carries on from earlier chapters ("Continuing: Spending while working · Saving into Fondo pensione · Target mix"), and **Add to This Chapter**: before retirement, a work phase (from the chapter's first day) or a contribution (in a later chapter, a one-off in its first year); in retirement, a pension from the chapter's first age or a later spending phase from its middle; in any, other income (from when work stops in the chapter it stops in, else from the chapter's first age) and an event in its first year. Each opens its sheet, titled for a new one ("New later spending"), and adds nothing until *Apply*.
  - **What happens**, on a card, in words that only read, their values in bold: "You take home **4.500 €** a month and spend **3.000 €**, so you save about 1.500 €.", "You stop working **as early as you can**, at 54 in 2042, and spend **3.000 €** a month, all from your savings.", "**State pension** pays **1.100 €** a month from **67**.", "In **2031** you spend **25.000 €** on **New car**." Amounts are a month's, from the plan's yearly ones, in today's money. An uncertain windfall says what it's worth to the answer: "At **62** you may receive **150.000 €** from **Inheritance**, **80%** likely; without it, your earliest age would be 56." ([PLANNER.md](PLANNER.md#ages-without)).
  - Under the words, a month's money as a bar, with a line under it: while working, "Spent 3.000 €" and "Saved 1.500 €", or, when pay falls short, what your savings add; retired, what comes from your savings and, once calculated, the tax on what's sold, as the chapter's average a month in the median run ("400 € of it tax, on average"; from its first whole year of retirement to its last, the years the run reaches, a year without tax counting as none). An average, not the first year's: the share of gain in what's sold grows over the years, as what was paid for what's left shrinks with each sale and with inflation while its value keeps its returns, so the first year pays the least. With pensions or other income, what they pay ("Pensions", "Other income", or "Income" for both) and what's left to draw or to spare.
  - **Along the way, typically**: the milestones the median future reaches in the chapter, as rows, the name and when ("400.000 €", "mid 2027"), four at most, then "And 2 more ahead." ([Milestones](#milestones)).
  - **What can go wrong**, once calculated: in the bridge, "In 3 in 100 futures, the money you can draw runs out before Fondo pensione opens at 67."; in a chapter where futures run out, "Most of the futures that run out here do so before 85."
- **The age they're cut at.** Work stops at the age the charts are for: one chosen under *If you stopped at another age*, else the levers', else the plan's own, else the earliest age the plan found, else the one recorded at the last check-in. A plan asking for the earliest age with none of these yet assumes 65 until it's calculated, and says so where work stops. When the charts are for an age chosen there, it says that, with *Plan's age*.
- **Outside the plan's years.** Inputs that apply in no year the plan runs (an event after its end, a work phase over before it starts, a pension without an age) are listed after the chapters as settings, like the rest. Without a birth date there are no chapters: a card asks for it instead.
- **What every chapter shares** is in the plan menu: *Assumptions…* opens a sheet of collapsible cards with a one-line summary each: **You** (the birth date, as in Settings), **Taxes**, **Assumptions** (inflation, shares above inflation, the tax on investments), **Target mix** and **Simulation**; *Target Mix…* and *Flexible Spending…* open their own sheets. The disclaimer ends the page.
- **Problems** are worded for the screen: accounts by their names, not their IDs ("A contribution goes into Fondo pensione, which the plan doesn't count; it's left out.").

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

- **Your round amounts.** While first launch's starting estimates are open and the import brought in real accounts that can stand for them (current and savings accounts for cash, investment accounts for investments, pension funds and TFR for the pension, property for the home, a mortgage for the mortgage; `Library.accountsReplacing(_:)`), each is listed, ticked, with what replaces it ("Replaced by Conto Fineco and Directa"). *Replace Estimates* replaces the ticked ones in one edit with a backup labeled `replace-estimates`: an estimate is closed the day before the real values start, with the first of them as its successor so charts continue, or removed when the real values reach back to its day (`Library.replacement(of:)`). Then the main plan runs, and *Undo Import* is no longer offered: undoing would leave the replacement behind, and both edits have backups in *Sync & backups*.
- **Your answer.** The first import into a library with a main plan and no recorded answer runs the plan on its own, as the tour does, unless estimates wait to be replaced. Either way the run records the answer for the latest check-in date and shows it here, with its progress, then as "Your last Monday at work could be 14 May 2052" over "At 58, in 9 of 10 futures.", with how it moved from the first sketch ("2 years sooner than your first sketch."), and *Open Plan*.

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
- **Done** says "Imported 13 months for 2 accounts", with *Undo Import* for them all. Each file's profile is saved with the import when *Remember these banks and senders* is on.

The iPhone takes the same steps as the Mac, for every kind of file: a file a saved profile fits exactly is read with it, and Continue goes through the steps to Review.

## Settings

| Section | Contents |
| --- | --- |
| Library | Location, *Show in Finder* (the library folder, `library.json` selected) or *Show in Files* (iPhone and iPad, a library in iCloud Drive only: Files can't see Application Support), and where to find it yourself (*iCloud Drive › Last Monday*), sync status, *Sync* ([The Sync screen](#the-sync-screen)), the newest 20 backups (*Show All N Backups* lists the rest; each with *Restore…*: after a confirmation that says how many files go back and to which day, the files as they are now are copied to a `restore` backup, then the backup's files are put back as they were, over any later changes, and the files it didn't have are deleted; a backup with a copy of an unreadable `library.json` can be restored while the library is read-only, which fixes it), the file format docs, and *Export as CSV…*: a sheet that writes the library as CSV files ([schema/README.md](schema/README.md#csv-export)), zipped as *Last Monday CSV 2026-09-30.zip*, with *Share…* and on the Mac *Save…* |
| You | Name, birth date, base currency, country (it picks the default inflation index), and **Inflation**: *Automatic: Italy* (the tax residence's index, else the base currency's; `inflationIndex` left out) or a choice of the euro area and every country with an index: an HICP, or the United States' and the United Kingdom's CPI |
| Prices | Price source per instrument kind: *Yahoo Finance (unofficial)* (so named wherever a price source is chosen or shown with an instrument; the footer says it has no official interface for apps and may stop working), also for crypto, gold-api.com, ECB via Frankfurter, and for inflation *Eurostat HICP, BLS (US), ONS (UK)*; fetch on check-in |
| Check-in | **A value is old after**: *45 days* (the default), *3 months*, *6 months* or *A year*, this device only. An account whose latest value is older is listed under *Needs attention* and marked stale in the accounts. The footer: "An account whose latest value is older is listed under Needs attention. If you type your balances every few months, choose a longer time: your answer stands on the latest values." |
| Spending | **Categories**, a screen of its own: the categories offered when you sort a line, the app's and your own, as badges, then *Add Category…* (a name and an emoji), then the hidden ones. One opens to change its name, emoji and color, and whether it's offered when sorting a line. A category isn't deleted, since lines keep it: hiding it is enough. Saved in `library.json` ([IMPORT.md](IMPORT.md#categories)). |
| Notifications | A screen of its own, with its summary ("Monthly and yearly", "Monthly", "Yearly", "Off"): see [Notifications](#notifications). |
| Privacy | Hide amounts, hide amounts when the app opens, and (iPhone and iPad) cover the app in the app switcher: the whole screen is covered while the app isn't active. [The app's lock](#the-apps-lock) too. |
| New design | *Use the new design*: see [The new design](#the-new-design). On by default, this device only. |
| Plus | Whether you have [Plus](#plus) and until when ("Lifetime", "Yearly, renews 3 Oct 2027", "Free month, until 3 Nov 2026", "Yearly, renewal pending", "Not yet"; the dates are hidden in feedback screenshots), *Get Plus…* (the paywall) without it, and *Restore Purchases*. |
| Test profiles | Debug and TestFlight builds only, after tapping the version seven times, and while a profile is open: *Your library* and each test profile, the one open ticked (tapping one opens it), *New Profile…* (a name, then it opens at first launch), *Start “name” Over…* for the profile that's open (after a confirmation, its library and settings are deleted and it opens at first launch), *Delete* in a profile's context menu, and *Hide This Section*. A profile's library is on this device only, never in iCloud Drive, and its settings are its own; the widgets and notes stay the real library's. While one is open, a strip along the window's top (its bottom on the Mac) says "Test profile “name”" with *Leave*. See [App/README.md](../App/README.md#test-profiles). |
| About | The version, the library's format and *Acknowledgments* (the licenses of the libraries that encrypted sync uses), and under them: "Results are estimates from a simplified model with the returns, taxes and pensions you enter. Plans take your income and pensions after tax, and tax your investments at the rates you set. They aren't financial, tax or legal advice: check important decisions with a professional." |

### Changed on two devices

Two devices can change the same thing before they sync. What needs no answer is settled ([SYNC.md](SYNC.md#what-the-app-asks)). The rest is asked where the number shows, and nothing waits for the answer: the value that counts until then is used everywhere.

- **Today** lists each question first under *Needs attention*: "Fondo pensione, Two balances for 30 September (Choose)", "September check-in, Done on two devices, 3 balances differ (Compare)", "Conto Fineco, Two imports, off by 42,90 € (Check)".
- **An account's page** shows the other value beside the one that counts, "also 18.775,12 € on your MacBook", with *Choose*.
- **A month's lines** that don't add up and may have a payment in twice offer to check it.

Each opens a sheet, and *Decide Later* closes it without an answer. A sheet that's open closes when another device's answer arrives:

- **Which balance is right?** The account and the date, the values with their device and time, the one that counts marked "Counts until you choose", *Type Another Amount…*, the balance before to compare with, and *Net worth with this*. For a plan's amount or age, each option says the last Monday at work it leads to.
- **You checked in on two devices.** The accounts that differ, a column for each device; *Use All* (on iPhone *All From MacBook*) or one by one. On the Mac the difference is a column too.
- **Is this the same payment?** The two lines, their dates and imports, and that the month adds up with one of them. *Same Payment, Count It Once* or *Two Payments, See All Lines*, which isn't asked again unless it's undone.

After an answer a banner says what counts, with *Undo*, until it's dismissed or the app closes. An answer or an *Undo* that comes after another device answered, or after the value changed, changes nothing, and the banner says so, without *Undo*. A sheet that stays open says it too: when the value changed, or when a check-in still has two accounts or more to choose for.

### The Sync screen

*Settings*, *Sync & backups*, *Sync*: whether the library is up to date and where it's stored, **For you to choose** (the questions above), **Settled for you**, the devices with *Add a Device…*, the recovery code, and the library that was in iCloud Drive ([SYNC.md](SYNC.md#setting-up)). A settled row says what happened and offers a way out: *See Lines* for a month imported on two devices, *Use Other* for the value that didn't count, *See Both* for a note, *Remove* for what was deleted on one device and changed on another ("Deleted on your MacBook, but changed on your iPhone. It stays."; an account stays "without what was deleted with it"). For an account, a plan or an instrument, *Remove* asks first, by its name, and deletes it as its own screen does. They're listed for 30 days. The footer says "None of these change your net worth or your plan" when that's so.

## Plus

The app is a free download with a paid tier, Plus, bought in the app with StoreKit 2.

- **Free:** tracking, check-ins, import, widgets, and one plan with its answer, and So far (each year against the yearly baselines check-ins save).
- **Plus:** more plans (*New Plan* and *Duplicate* when there's a plan already, and *Save as a New Plan…*), the levers, and *Export Calculations…*. In the new design also *What if* and *Pick your own date*; budgets and *Something ahead* are free. `PlusFeature` is the one place that says so: a case for each feature, and `free` for those that need no Plus after all. The new design's page lists what's free and what isn't from it (`PlusWords`). Without Plus the levers rest at the plan's values, with *Move the Levers…*.
- **Products:** *Yearly*, an auto-renewing subscription (about 35 EUR/USD) with the first month free for new subscribers, and *Lifetime*, a one-time purchase (about 100 EUR/USD). The trial is a month because the app's rhythm is the monthly check-in: a month lets you see Plus work once before you pay. The prices are the App Store's, in your storefront's currency.
- **The paywall** opens only from an action that needs Plus, or from Settings' *Get Plus…*; never at first launch or during the tour. Its title names what was asked for ("The levers come with Plus"), then what's free, what Plus adds (a line each), *Yearly* ("First month free, then 34,99 € a year", or "34,99 € a year" once you've had the month, asked again each time it opens) and *Lifetime* ("99,99 € once"), that the subscription renews until cancelled and that your plans and files stay yours either way, and *Restore Purchases*. *Not Now* closes it. Once Plus is bought, restored or approved, it closes and what was asked for goes on (the levers move, the plan is made).
- **In the new design** the paywall and *Plus* in Settings are one page (`PlusPage`): "Free for good", "With Plus", the two prices beside each other to choose from, and *Get Plus*.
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

- **Monthly** (on the chosen day and time): "September check-in", "You could retire at 54, 2 years sooner than in January. 5 years of spending is 80% there. Import September's files to see where you stand." The age is compared with the year's first check-in, or with the one a year before when this is the year's first. The milestone sentence only when the next one is 80% there or more. Touched and held, it shows a picture: the age at the last 12 check-ins as a step line, and the next milestone when it's close. *Import Files* and *Open the App* are its actions; tapping it opens the check-in. Without an answer yet: "Import September's files, then calculate your plan to see when you could retire." When every open account in net worth takes typed values, not counting starting estimates, which take them whichever way you keep up (`CheckInGlance.typesValues`), the notes ask you to type instead: "Type your balances to see where you stand.", "Type your balances, then calculate your plan to see when you could retire.", "Catch up by typing your balances: one check-in covers those months.", "One check-in covers the months since then, whenever it suits you." and "Type December's balances, then see how your 2026 went." The note asks for the month a check-in on its day is for: its own month in the month's last 7 days, else the month before, so with *Day* 5 the 5 November note is "October check-in", and none comes on a day when that month is done.
- **Catching up:** with 2 or 3 months owed, the monthly note asks for them together ("Catch up by importing August's, September's and October's files together."); from 4 months owed, one note a quarter, "The months since then import together, whenever it suits you." Never a growing pile of nags.
- **Your year** (3 January, 10:00): "Your 2026", "You could retire at 54, 2 years sooner than a year ago. You saved about 8 months of expenses and passed 3 milestones. See your year." It opens last year on [So far](#the-year). Before December's check-in: "Import December's files, then see how your 2026 went."
- **Birthday** (10:00, with a birth date): "42 today", "Your last Monday is about 15 years away: you could retire at 54, in March 2042, in 9 of 10 futures."
- **Records anniversary** (the first record's day, 10:00): "Five years of records", "Since October 2021 the age you could retire at went from 58 to 54, and you went from 21% to 58% of what retiring today needs."
- **Plan check-up** (a year after the main plan last changed, then each year, 10:00): "Base case, a year on", "Your plan last changed in October 2025. Do its pay, spending and retirement age still fit your life? A few minutes keeps the answer honest." It opens the plan.

At most one note a day: the monthly note keeps its day, and a yearly note that falls on it moves to the next free day. Notes are planned for the next 12 months.

## Design system

**Look.**

- System components and Liquid Glass on iOS 26 and macOS 26: a floating tab bar and toolbars, sheets with detents, and the sidebar.
- Glass is only for controls that float above content (the tab bar accessory, floating buttons). Content (numbers, charts, forms) sits on plain surfaces, where it's most legible.
- **Surfaces.** White cards on a light grey page (`#f2f2f7`), as the system's grouped lists draw them; black and `#1c1c1e` in dark mode. Cards have large corners (22 pt) and no border on iPhone and iPad, and smaller corners (12 pt) with a hairline edge on the Mac (`cardSurface()`). Everything on a screen sits on a card, a chart included; nothing floats on the page except the screen's title and its picker.
- **Rows before tiles.** Figures are rows on a card (`CardRows`, `CardRow`): the label on the left in ink, the value on the right in grey, a hairline between rows. No grids of figure tiles, except the tiles [Tiles](#tiles) lists. A card holds one idea; a screen has few cards.
- **One line.** A row's label and its value share a line when both fit in full; when they don't, the value goes under the label and both wrap, so neither is cut and a row never makes the page wider than the screen. A chip, a legend and a chart's labels stay on one line. Only sentences wrap, and a card keeps them to one or two.
- **Pages that give way.** Pages don't split into side columns: a wider page fits more tiles to a row ([Tiles](#tiles)), and a chart takes the page's width. Today's answer has net worth beside it, two rows high, only when a row has four slots or six; the plan's levers go under the answer when both don't fit. A legend's items wrap onto more rows at their own widths (`FlowRows`).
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

**Empty states and first launch.** Every empty screen has one clear next step. First launch is a short tour, full screen from start to finish, that ends on an answer: a few rough questions, the main plan calculated in the tour, and only then files, as the way to sharpen it. *Back* and the primary button sit along the bottom; "Step 2 of 7", over a thin bar, sits at the top of every step after the welcome. Every question after your age can be left empty, and the app opens on a usable library either way:

1. **Welcome**: a blank calendar page, "When could your last Monday at work be?", and three lines with icons: *Your retirement age* (the earliest age, and how likely it is to work), *A monthly check-in* (type your balances or import your statements, and the answer moves with them), *Your data stays with you* (on the person's devices, synced through iCloud end-to-end encrypted, no account, no server). *Get Started*.
2. **About you**: your age ("The answer is an age, so the app needs yours."), a menu from 18 to 90 (below the plan's default end age, 95) that starts unset (none is made up), and *Continue* waits for it; the tour saves it as a birth date half a year past your last birthday, and "You can set your exact birth date later in Settings."; the country and currency, starting from the device's region, with what they set ("Totals in Euro, adjusted for inflation with Italy's prices."). There's nothing to choose about sync, which is always on ([SYNC.md](SYNC.md#setting-up)).
3. **Your money**: rough amounts of what you have today (cash and savings, investments, a pension you can't access yet with the age it's available from, and optionally the home's value, with the mortgage still owed on it once a value is entered; a mortgage without a home value is left out; and optionally other debts: "Car loans, student loans, anything you still owe besides a mortgage."), and take-home pay, spending and what goes *Into your pension* a month ("What you or your employer pay in before your pay reaches you. It counts as saving."), with the saving worked out as you type ("You save about 1.200 € a month, a third of your pay."). The pension's age shows once the pension has an amount or something is paid into it. *I've already stopped working* hides the pay and what's paid into a pension: spending is then what you live on now. Each amount is a filled field with the currency inside it ("0 €"), so it reads as a place to type. A negative amount says "Amounts can't be negative." and keeps *See My Answer* off.
4. **Pension and retirement**: the state pension a month and from what age, empty for none (the more cautious plan); when to retire, *As early as possible* or *At a set age* (30 to 85), and spending in retirement a month, empty to spend what you spend now (its placeholder); neither once you've stopped working; and the tax on investment gains, prefilled for the country (`CountryDefaults`) and changeable, empty for none. A negative amount says "Amounts can't be negative." and keeps *See My Answer* off. *See My Answer* creates the library with the settings chosen, the starting amounts as estimates and the main plan, then shows the answer.
5. **The answer**: the main plan runs here, with its progress ("Calculating thousands of simulated futures…") under a blank calendar page, and records the first answer as a check-in does. Then "Your last Monday at work could be", the date as the screen's hero ("14 May 2052") and how sure, with that it's a sketch ("At 64, in 9 of 10 futures. It's a first sketch from your rough amounts. Your real balances make it more accurate."), or without a date "Your first answer" with "Yes." or "Not yet." and the answer in a sentence. Under it one card: a small fan of futures marked at the age, and one lever worked out already ("Saving 340 € more a month would make it 2050.", two quick runs of the plan as it is and saving more). A small *What the answer stands on* (ⓘ) explains what the fan's bands are, the estimates and replacing them. Once you've stopped working, the plan retires at your age today and the answer is whether your money lasts: "Yes." or "Not quite.", "Your money lasts to 95 in at least 9 of 10 futures." (or "in 7 of 10 futures. Your plan aims for 9 of 10."), and what you could spend ("Spending up to 2.300 € a month lasts in 9 of 10 futures."), with no lever. A plan that can't be calculated says why, and "You can continue: the app calculates your plan once it can." *Continue* goes on. Once the answer is there, *Back* returns to the questions while the library holds only what the tour added (no files imported yet); *See My Answer* then replaces those estimates and the plan. A library already in iCloud Drive without a birth date asks for your age here, the same menu, and without amounts or a plan it says what's missing.
6. **What your records show**: "Your answer works from balances alone. Each month you can also record what came in, what you spent and what you added, so the app can show you these. The numbers are an example." Four tiles marked *Example*, with made-up numbers in the tour's currency (`OnboardingRecordsExample`): *Your pay in September* (came in, tax, spent and *You saved*, with the savings rate in a ring), *Your net worth in September* (*You saved*, *Markets* and *Net worth* as three bars), *Savings rate by month* (bars against the plan's rate, dashed) and the year so far against the plan of January ("Ahead of what you planned in January"), each with a line on what it tells you. Then "You get these whether you type your numbers or import your statements. The next step lets you choose."
7. **Keep your answer up to date**: "Your answer uses the rough amounts you entered. Choose how you'd like to update them. You can change this for each account later." Three choices, the first chosen, each saying what it gives:
   - *Type your balances*: "At each check-in, type what each account holds. You also type what came in, what you spent and what you added." Under it, *Your accounts*: each starting estimate in a field with its name without "(estimate)" to rename it, and its kind and amount, and that each check-in asks for each balance and what moved ([ACCOUNTS.md](ACCOUNTS.md#typed-values)). *Continue* makes the estimates accounts of your own whose values you type, in one edit with a backup labeled `adopt-estimates` (`Library.adoptStartingEstimates(names:)`): each loses its `estimate` tag and takes the name typed, and the investments become a brokerage account recorded as a balance. Their values stay, so the next check-in saves the year's baseline as for any account. The rough amount is each account's first value, so the step from it to the real balance at the first check-in counts as a change like any other: for an investment or a pension, what you added is saved and the rest is markets.
   - *Import your statements*: which files work and where they come from (bank statements, broker exports), the starter spreadsheet for a home, pension and debts that have no export (*Save Starter Spreadsheet…*, a CSV with today's row and the home, mortgage and pension estimates' amounts, the mortgage's as owed), and on the iPhone and iPad that importing is easier on the Mac, where an iCloud library already is. *Import Files…* pushes the import on the tour's own stack, and *Continue* is beside it once files were imported.
   - *Decide later*: "Keep your rough amounts for now. The app shows how to update them."
8. **Reminders**: this month's note as it would come, with the answer in it, and the *Monthly note* and *Your year* toggles, both on ([Notifications](#notifications)); where to add the widget; and the disclaimer in a line, with *Read More* showing the whole text. *Start* turns on the notes ticked and opens Today.

On the Mac, and on the iPad in a regular width, the money and pension steps show an estimate beside them that moves as you type: a few hundred futures of the library and plan *See My Answer* would create, in memory, with how the age moved since the last change; once you've stopped working, whether your money lasts ("Your money lasts", "Your money runs short"), with no change line.

**Starting estimates.** Each amount you have today becomes an account of its own, named "(estimate)" and tagged `estimate` (`StarterSetup`): cash and savings as a savings account, investments as equity, the pension as a pension fund available from its age, the home as property and its mortgage as a debt, both left out of the plan, so net worth counts the home's equity and the answer doesn't, and other debts as a loan, in net worth but left out of the plan, since spending pays it off. A pension that only has money paid into it is an estimate of 0. Each has one value on the day, written in one edit with a backup labeled `starting-estimates`, so they show and undo like an import's. Until it's closed, an estimate's value can be corrected by hand with *Update Value…* on its page, or *Update* in the check-in, whatever its kind ([Accounts](#accounts)). The plan, "Base case", retires at the age chosen, as early as works, or at your age today once you've stopped working, spends what was entered (in retirement too, unless that was entered on its own), has a work phase paying the pay until retirement, the state pension from its age, and the tax rate. What's paid into the pension a month is a yearly contribution into the pension's estimate until retirement, paid on top of the pay (`onTopOfPay`), since it's paid before your pay reaches you (`StarterSetup.addPensionContribution`): the work phase pays what reaches your bank account, what pay less spending saves goes where it did, and the pension gets the contribution on top. A library that already has accounts or plans (synced from another device) keeps them and gets neither; outside the euro a plan needs spending entered. The first answer stands on the estimates, and its day saves no yearly baseline. After an import, Done offers to replace them ([Import](#import-mac-first)), and a plan's contribution into the pension's estimate goes into the pension that replaces it.

A tour left before *Start* (the app closed after *See My Answer*) isn't shown again: the library opens as usual.

**Haptics.** A light tap on save, and when a lever moves the earliest retirement age.

## Tiles

Today's glance, made to be used elsewhere too: tiles sized on the home screen's grid of icons, as widgets are, 2 × 2 (small) or 2 × 4 (wide), in rows (`TileGrid`): two small tiles to a row on iPhone in portrait, and four or six on a wider page, never three or five, so a wide tile or two stacked half tiles always line up with the rows around them, and a tile stays near its iPhone size (at least 160 points wide) instead of growing with the page; a page with room for three but not four (the smaller iPhones in landscape) keeps two wider slots. A row that isn't full leaves its last slots empty. A row is as tall as a small tile is wide, at most 176 points, so a wider slot (the iPad upright, where a row still has two) doesn't make tiles taller; or taller when larger type needs it. Every tile reads the same way: a heading that says what the figure is on its own, the figure, and a line under the figure (`TileCaption`) that says what it's of or when, never beside it, so neither is cut. A line that pairs two parts ("▲ +36.210 € in a year", "91% there" and "early 2029", a bar's name and its amount) puts the second under the first in a slot too narrow for both (`LineOrStack`), and a milestone's name wraps, so no text is cut short. A figure that says it all with a few words is a half tile (1 × 2, `HalfTile`): its heading, the figure and its line, two stacked in a small tile's slot. A full tile takes its whole row, as a chart does. A tile has the card's corners and a pastel tint (`TileTint`: butter, mint, lilac, peach, sky and pink, each with its own ink and accent, in light and dark), or the plain card. Text is in the tint's ink, secondary text a little lighter, and a step smaller than a card's, as a widget's is ([Type](#design-system)): the heading a semibold footnote, lines subheadlines, the line under the figure a footnote, and every tile's figure the same size (`Font.figure`), so a row of tiles reads as one; bars and lines are in its accent, which reaches 3:1 on the tint. A tile's label leads with an emoji that says what it is: one per kind of milestone, 🎉 when one is passed, and one for each figure (📊 net worth, 🐷 the savings rate, 💰 what was saved, 🌤️ what moved it, 📈 or 📉 markets, 💶 what came in (💵 in dollars, 💷 in pounds, 💴 in yen), 🛒 what was spent, 🎯 how sure, 🏁 what's left, 🛍️ what you could spend, 🌱 interest). The net worth tile is on the plain card, its line in the sky tint's accent (it shows no projection, so it needn't be ink). A tile that opens something is a button to where its numbers are explained. Where they are:
- **Today:** net worth, the next milestone and the savings rate; net worth change this year, the next check-in and if you stopped saving now (half), your pay and your net worth at the last check-in (wide each); the milestones coming up. Where a row has four slots or six, net worth is two slots wide and two rows high beside the answer, the two of the last check-in beside it with six slots, and the rest go under them.
- **So far:** what you saved over what markets did (half) beside your money now (or at the year's end), small; the year's savings rate over its spending a month (half), and the earliest age to stop over the check-ins this year (half). *All Milestones* has the next milestone and saving nothing more wide, and a wide tile for each kind of milestone.
- **Ahead:** spending you can afford, if you stopped saving now and saving as much as last year (half), needed to retire today, money left at the end and taxes from now to the end (half), and the ages you could stop at across the row.
- **An account** (iPhone and iPad): what its latest value saved, and its interest.

## Widgets

The glance: how am I doing, without opening the app. On the home screen of the iPhone and iPad, the iPhone's lock screen, and the Mac's desktop and Notification Center. Tapping one opens the app where it belongs: *Last Monday* and *Net worth* on Today, *Check-in* on the check-in, *Next milestone* on the main plan. The new design has [more of them](#widgets-of-the-new-design).

| Widget | Sizes | What it shows |
| --- | --- | --- |
| **Last Monday** | small, medium; lock screen inline and rectangular | your last Monday at work, as the main plan works it out: "27 Mar 2051", with "At 63, a year sooner" when the age moved since the check-in before, else "At 63, in 9 of 10 futures" ("You could stop today" or "Not yet" when there's no date). The small one sits on the app icon's dusk; the medium one has the date in full ("27 March 2051"), the age and how sure, and how it moved ("A year sooner since September"). On the lock screen: "Last Monday 27 Mar 2051" in a line, or "Last Monday", the date, and the age with how it moved |
| **Net worth** | small, medium, large; lock screen rectangular and circular | the total today, as on Today, this year's change (or the change at the latest check-in), and the last 12 months' month ends as a line in ink. The medium one adds "Last Monday 27 Mar 2051 · at 63" ("Your last Monday at work appears here." before there's one); the large one is everything at once, with the last Monday and how it moved. On the lock screen, the changes in per cent |
| **Check-in** | small; lock screen circular | the days to the next check-in, with how much of the month has gone ("Check-in · 8 days to go · October, due 31 Oct"); once it's due, the month and "Start check-in". On the lock screen, "26 days", or "Due" with the month |
| **Next milestone** | small; lock screen rectangular | the main plan's next milestone ([Milestones](#milestones)): "400.000 €", its bar, "78% there", "Typically by mid 2027". On the lock screen without its amount: "A round amount" |

- **Where the numbers come from:** Today's. Net worth today, as of the day the app last wrote the snapshot ("Today", or "8 Oct" when it hasn't been opened since: nothing changes your values without the app), and the main plan's latest results, or else the answer recorded at the last check-in. Results calculated before the base currency changed aren't shown, as in the app. The widgets never open the library or run the plan: the app writes a small snapshot of what they show into an App Group whenever the library or the answer changes, and they draw it. What depends on the day, like the days to the check-in, is worked out each day from its dates.
- *Last Monday* keeps the kind of the countdown widget it took the place of, so a widget already placed becomes it.
- **Locked:** amounts draw as placeholders and changes show in per cent, as with the eye button; bars and lines keep their shape. Lock screen widgets never show amounts.
- **Empty states** say what's missing in a sentence: open the app ("Open the app to see your answer"), the first check-in, the plan's answer.
- **Tone:** as in the app. The date comes with how sure it is, or with how it moved; an earliest age that moved sooner is green, one that moved later is said plainly, in grey.
- The widget gallery shows made-up numbers, never yours.

## The new design

The app opens in the new design. *Use the new design* in Settings, a setting of the device, goes back to the old one, which the sections above call today's: its Today, So far and Ahead, and the pages they open. Both designs read the same library, and share onboarding, notes and the pages that have no section of their own here.

**Places.** On the phone a floating bar holds three, with a round "+" beside it. Tapping the place that's open goes back to its first page. On the Mac and iPad they're in [the sidebar](#the-mac-and-ipad), with "+" at its foot.

- **Plan:** the date, what each group of spending costs in working time, what if, and life ahead.
- **Budget:** a month, a year and a month's transactions.
- **Accounts:** what you have, now and over time, on budget and off budget.
- **"+":** [what to add](#adding), and finishing a month that has ended. A dot marks it while a month waits.

What opens Today in today's design, [a widget](#widgets-of-the-new-design) or a note, opens Plan. What opens So far opens Budget's year.

**The answer is a date,** a Monday: "You can stop on 21 March 2044. In 17 years, at 55".

**Mondays are counted in four places only,** where something moves the date: the bar that shows a trial's effect ("30 Mondays sooner · Undo · Keep"), adding something ahead, the Plan screen's one suggestion, and one line at the end of a month. Everything else shows a date, an amount, or months and years.

**A change is a trial first.** A bar on every screen shows what a changed budget or plan does to the date, with *Undo* and *Keep*. Nothing is saved until *Keep*. One plan is tried at a time, and the change is forgotten when the app closes. When the plan is changed elsewhere, on another device for example, the trial moves onto the new plan. It ends, and the bar says so, when something it changed is gone.

**Going over a budget is information.** The screen shows the amount and its effect on the date. It doesn't block or scold.

**Look.** Calm screens for everyday work, and blocks for overviews. A block is a tile in a treemap: its area is the amount and its color is the group.

| Color | Light | Dark |
| --- | --- | --- |
| Accent: the main button, the money you keep, with white text | `#0c6f78` | `#0c6f78` |
| Links, and lines in charts | `#0a747e` | `#5cc6d0` |
| Quiet button: fill, text | `#e2f2f3`, `#0a5d65` | `#12363a`, `#a9e4ea` |
| Over budget | `#a33b00` | `#ffb48a` |

The page, cards and text keep [the app's colors](#design-system). A category's color gives its block three: the surface (blue `#cbdbff`), the text on it (`#0f2c73`), and a solid step for bars and dots (`#3d6fe0`), each with a dark pair. They're color sets in the app (`Calm`, `BlockTint`), and `BlockColorTests` checks their contrast on Linux: text 4.5:1, bars and dots 3:1 on a card and on the page.

**Blocks** (`BlockMap`; Glance's `Treemap` lays them out). The largest is at the top left. Each shows as much as fits: its emoji, name and value, without the name, or the emoji alone. Blocks that would be less than 44 pt wide or tall share one, which opens a menu of them.

- Cards have corners of 26 pt on the phone and 22 pt on the Mac. Screen titles are bold, 32 to 38 pt on the phone.
- Touch targets are at least 44 pt.
- iPad uses the Mac's layout at a regular width and the phone's at a compact one.
- At the largest text sizes a list takes the treemap's place. Each block has a VoiceOver label: "Groceries, 565 € of 520 €, over by 45 €".
- Blocks can be in groups (`NestedBlockMap`): the blocks of a group share a part of the map and its color, small ones of a group share a block, and so do small groups.
- While amounts are hidden, the blocks are all the same size and in the order given, in the list too, because their areas and an order by them give amounts away.

**Only what the app knows.** It shows how far the date moved, and the largest of markets, saved and plan changed. It doesn't guess at reasons, such as why shares rose or whether a subscription is used.

### The Mac and iPad

**The sidebar** has Plan, *Life ahead*, *What if*, Budget and Accounts, then the open accounts, *On budget* and *Off budget*, each with its color and what it's worth, and *Bring In Files*. *Life ahead* and *What if* are there once there's a plan. An account's row opens its page. While a page without a row is open, such as a closed account's, none is selected.

**Two columns.** Where the page beside the sidebar is at least 820 pt wide, these show two things side by side, and each scrolls on its own. In a narrower window they're one page, as on the phone.

| Page | Left | Right |
| --- | --- | --- |
| Plan | The day, the blocks, your money and the pages | The suggestion, and [the group](#a-group-of-spending) chosen in the blocks, which has a border there |
| Budget, a month | Where the money went | Against your budget, and what's paid every month |
| Budget, transactions | The list | [The one chosen](#one-transaction). It stays there once it's saved, while the list has it |
| Accounts | What you have now and the accounts | How it grew |

The right side begins with the group with the largest block, or the first one while amounts are hidden, and with the first transaction of the list. A year of the budget, *Life ahead* with its parts side by side, and *What if* with its tiles in a row take the whole width.

### The menu bar item

On the Mac, "🌴 21 Mar 2044" in the menu bar: the day you can stop, always in sight. It's off until *Show the day in the menu bar* is on in [Settings](#the-settings-page), and dragging it out of the menu bar turns it off. A click opens a panel:

- "You can stop on", the day in full, and "In 17 years, at 55".
- The latest month's [blocks](#the-new-design). Tapping one opens Budget.
- *Bring in files*, *Paid in cash* ([its page](#paid-in-cash)) and *Open*. Each brings the app's window to the front, or opens one.

Hidden amounts are hidden here too, and the day stays. It shows while the app runs, also without a window.

### Widgets of the new design

| Widget | Sizes | What it shows |
| --- | --- | --- |
| **Your month** | medium, large | The month, the days to go, and where its money went in [blocks](#the-new-design), with what you kept. Blocks too small to read share one |
| **Left in the budget** | medium; lock screen rectangular and circular | "Left in December · 8 days to go", and three groups, each with a bar and what's left or over: those over their budget, then those with the smallest share of it left. A group that's about on budget, such as rent, comes last. On the lock screen the first of them by its name, in per cent ("🚌 Transport", "36% left"), or the share left of the whole budget as a ring around "24% in all" |
| **Paid in cash** | small; lock screen circular | "Paid something in cash?". It shows nothing of yours |

- **The month** is the latest one with something in it, as Budget opens on. Once it's over there are no days to go.
- **Tapping** *Your month* and *Left in the budget* opens Budget (So far, in today's design). *Paid in cash* opens [its page](#paid-in-cash) as a sheet: at once with one wallet, else first which wallet, or a new one.
- **Today's widgets change with the design,** and keep their place. *Last Monday* sits on teal: "🌴 You can stop on 21 March 2044", the medium one with "In 17 years, at 55". *Net worth* is "What you have", with that date under it. *Check-in* is "Finish the month", and once it's due "Finish December".
- **Locked:** the blocks are all the same size, and what's left shows in per cent. The lock screen never shows an amount.
- **The notes** say the date too: "Finish December", "You can stop on 21 March 2044, 2 years sooner than in January.", and on your birthday "You can stop on 21 March 2044, about 17 years away."

### The Plan screen

It shows the main plan, or the first one, and calculates it on its own, as Ahead does.

- **The day**, large: "You can stop · 21 March 2044 · In 17 years, at 55". While a change is tried it's the day with the change. "No date yet" says that spending less or earning more brings one. A plan whose last answer was recorded without a day shows its age, "At 55", until it's calculated.
- **What stands in its way,** as banners under the day, only while something does: the library's own state, such as a file that can't be read or a library that's read-only; why the plan can't run; and "Money could run short: in 12 of 100 futures, before your pension money opens at 67", from 5 of 100 on. That's the plan as it is, also while a change is tried.
- **Starting out,** as a card under the banners: "Your answer uses rough amounts" while accounts still hold the estimates from the first launch, with *Bring In Files…*, and "Bring in your first values" in a library without a check-in. [The yearly notes](#notifications) are offered once, under the last card, when there's an answer.
- **What spending costs in time.** A block for each group of the plan's [spending lines](PLANNER.md#spending-lines): how much longer you work to pay for it, "4.8 yr". The times come a few seconds after the day, and are kept with the plan's results on the device. Until then, and when there's no day, the blocks show the groups' budgets a month. The times don't add up, so there's no total. A plan with one total and no lines offers *Divide It*: lines from what you usually spend, tried like any change, that leave the date as it is.
- **One suggestion**, when a group usually costs clearly less than its budget: "Travel runs 60 € a month under budget. Count on it and stop 12 Mondays sooner." *Use It* tries it. It needs three months of sorted spending (PLANNER.md, "What you usually spend"), and doesn't show while something is being tried.
- **Your money** until the plan's end, in the middle one of the futures, with a mark on the day you stop and what you'd have then.
- **Your life ahead**, **A month once you stop**, **Pick your own date**, **What if**, **Plans side by side**, **How sure** and **How it's going** open the pages below. *Pick your own date* and *What if* come with [Plus](#plus). Everything in the app that opens another plan or a sheet of a plan opens today's Ahead for it.

### A group of spending

Tapping a block opens the group's page.

- **How long you work for it**, on the group's color: "23 months. Without it you could stop on 16 September 2041." With another budget being tried the time follows it, and the day at the top is the one with the change.
- **Two budgets a month to drag**, until you stop and after that, in steps of 10. They change the group's lines without dates in proportion. A line that starts or ends, such as a mortgage, stands under them and stays.
- **Its categories this month**, each with what's spent, a bar and what's left or over. Within a twentieth of the budget it's "on budget".
- **The month and the eleven before it** as bars with the budget as a line, and the month's five latest transactions, each opening its page. *All 12 Transactions* shows the group's in Budget. A closed month is held against the budget it closed with, and shows no budgets for its categories once the plan's budget for the group is another one.
- Opened from Budget it shows the month that was up there. With no plan, or a plan with one total, it shows the spending alone.

### The Budget screen

Where a month's money went ([PROGRESS.md](PROGRESS.md#the-budget-month)). It opens on the latest month with something to show, and arrows go back to the first one with a record of an account on budget. The day you could stop is over it and opens Plan.

- **Came in, went out, kept**, as three tiles. When more went out, the third says "More out than in", in orange.
- **Where it went**, as blocks: each group, what no category explains (*Not sorted*), tax, and what you kept. A switch under them shows *All 31 categories* instead, each in its group's color and next to the others of its group. A group's block opens its page, *You kept* the year, *Tax* its transactions, and *Not sorted* [the page to sort them](#sorting).
- **What's missing** is said under the blocks: a card whose statement hasn't come, an account whose balance changed without a line, an amount that couldn't be converted, a one-off that isn't counted.
- **Against your budget:** a row for each group with a budget, with what's left or over and a bar, and *Everything else*. With all categories shown, a group's categories stand under it. The budgets follow a change being tried; a closed month keeps its own. An earlier month without one is held "Against today's budget". *Change* opens the page below. A plan with one total offers to divide it by what you usually spend.
- **Paid every month**, on the latest month once there's something to say, opens [its page](#paid-every-month).
- **A month with nothing recorded** offers to bring in files.

### Paid every month

What's paid at a steady interval, found in the bank lines ([PROGRESS.md](PROGRESS.md#regular-payments)): "1.418 € before you’ve bought anything", as blocks and as a list, the largest first. A row says who it's paid to, its category, and what changed: "4 € more since September", or "on average" for a bill that is another amount each time. **Once a year** lists those paid yearly, with their month. Tapping one opens its latest transaction. While amounts are hidden, the list is by name.

### A month's transactions

*Transactions* beside *Month* and *Year*: every line of the accounts on budget that's dated in the month, as the month counts it ([PROGRESS.md](PROGRESS.md#the-budget-month)), newest first.

- **By day**, each with what was spent on it. A row is the bank's text, its category or what else it is ("Moved to Conto deposito", "Not counted"), and the amount. Money in has a plus.
- **Search** finds the bank's text, a note, a category or a group.
- **Chips:** all, new ones nobody has checked, not sorted, came in, each group, then tax, moved, not counted and removed, each while the month has some. A group's chip brings a second row with its categories. Tapping a chosen chip goes back.
- **What no transaction says**, such as totals typed by hand, is under the list, with a way to today's *Money In and Out*.

### One transaction

- **On its category's color:** the day, the bank's text, the amount, the account and what it counts as. A card's purchase that the month doesn't count says why.
- **The groups** as tiles, and under them the chosen one's categories. *New…* adds a group.
- **Split It** opens [its split](#splitting-a-transaction). A split one shows each part under the groups, with both groups chosen, and choosing one puts all of it there.
- **Split It** opens [its split](#splitting-a-transaction). A split one shows each part under the groups, with both groups chosen, and choosing one puts all of it there.
- **What it is:** spending, income, tax, moved, a one-off, or interest where the account records it. Money in can be *Money back*, which lowers what its category spent. Moved asks which account.
- **Always do this for Esselunga** changes the month's others with the same words that nobody has checked, and sorts the next ones brought in. It's off until it's turned on.
- **Leave it out of my budget** counts it nowhere.
- **A note**, *Remove* for one that's there twice, and *All 3 from Esselunga this month*.
- *Save* keeps it all at once. While nothing is changed on a new one it's *Looks Right*, which checks it.

### Adding

What the "+" opens, a sheet of tiles, each in its color with a few words on what it's for.

- **Files from the bank:** [the page below](#files-from-the-bank).
- **Paid in cash:** [its page](#paid-in-cash), in the same sheet. Without a wallet it makes one first and goes on, and with several a list asks which.
- **A balance** and **a trade:** [typing a balance](#typing-a-balance) or [a trade](#adding-a-trade) of the one account they can be for. With several, a list asks which. They're there once an open account has typed balances, or trades.
- **Something ahead:** [the page](#something-ahead) of the plan, once there is a plan.
- **An account:** [its sheet](#adding-an-account).
- **Finish November** below them once November has ended ([the end of a month](#the-end-of-a-month)), *Continue November* when it's half done, and else *Check In Now*, which is quieter.

### Paid in cash

What a [wallet](ACCOUNTS.md#the-wallet) pays: the amount on large keys on the phone and iPad, and in a field on the Mac, over what's in the wallet now. Tapping one of the groups saves it as today's, or as another day's since the wallet was last counted: what was gone before that has its categories already. The page then says "12 € went to 🛒 Groceries" with *Undo*, and takes the next one; *Done* closes it. What's paid after the wallet was counted on the same day comes off that count, down to nothing. In a list such a transaction is called *Paid in cash*. It opens from the "+" and from the wallet's page.

### Counting your cash

*Count Your Cash* on a wallet's page asks "How much cash is left in your wallet?", to type or drag, over what it had at the last count, what came from the machine since and what's been said already.

- **So you spent 115 € in cash** follows from it. What no transaction says is spread over the four categories cash went to most in the last three months, in the same proportions and in whole amounts. A slider for each changes it: more comes from what's *Not sorted*, then from the others, and less is not sorted. *Add a Category* gives another one what's left. Without cash paid in those months it's all not sorted.
- **More than there should be** says so, and that cash taken out may not be here until the bank's file is. It's saved as counted.
- *Looks Right* saves the count as today's balance, and a transaction for each category. What's not sorted stays in the month as that.
- The sliders aren't there while amounts are hidden, since where they stand says how much.

### Files from the bank

What *Files from the bank* in the "+" opens, and *Bring In Files* in the sidebar: a sheet on the phone, a page on the Mac and iPad that keeps its import. Files are chosen, or dropped on it, one or many. Nothing is saved until the main button is tapped.

- **On top** the bank and the file, and "33 lines, and 5 need you".
- **A mosaic** of the lines by day, each a small tile in its group's color. One to sort has a "?", and one the library has already is empty. A long file shows its latest 66.
- **What needs an answer**, only when something does: which account a file is of, a file that can be read in more than one way, the balance before its first line, a value that isn't the one you entered, days two files both cover or none does, rows that can't be read. *Bring In* waits for those it can't do without, and takes the import's own suggestion for the others.
- **What becomes of the lines**, each with a count: to sort (the latest three shops and how many more), sorted already, came in, moved between your accounts, something else (tax, one-offs, what the budget leaves out), and already here, which are left out. They're counted as the month's budget counts them.
- **A card for each file:** its account, its days, how the account was found and its last line as it's read. *Change* opens its columns, its days and its account, or leaves it out.
- **Bring In 33 Lines** saves them. The page then says "33 lines are in", with *Undo*, and its main button is *Sort the 5*, which opens [sorting](#sorting) on the latest month. With nothing to sort it's *Done*.
- *Everything It Changes…* opens [today's Review](#import-mac-first) of the same files. A spreadsheet or a broker's transactions go through today's steps too.

**Which column is which?** is a sheet: each column with its first value and what it holds (Day, Shop, Details, Amount, Money In, Money Out, Balance or Skip), whether every line can be read, and how days and amounts are written. The next file from the bank is read the same way. *Cancel* puts everything back.

### Sorting

What *Not sorted* on a month opens, and *Sort the 5* above its list: the month's spending without a category, one at a time.

- **On top** who it's from, the amount, the day and the account, and the bank's text when it says more.
- **A suggestion** in its color, with what it goes by: "3 of 4 from SUMUP went here" ([IMPORT.md](IMPORT.md#categories)). Under it the groups. A tap sorts the transaction and brings the next.
- **Always do this for Luca** is on here, unlike on [a transaction's page](#one-transaction): it sorts the month's others with the same words that nobody checked, and the next ones brought in. It's on again for each transaction, but starts off when another with the same words isn't spending, such as money moved to someone you also paid.
- *Split It*, *Something Else…* for what isn't spending or needs a closer look, which opens its page, and *Later*, which puts it off.
- **Undo** takes the last one back, with the others it changed and what it remembered, until something else changes them.
- **At the end** of a month "November is sorted" and "You kept 1.402 €", with a block for each group, tax and what was kept, and "4.190 € came in and 2.788 € went out, 115 € of it in cash." *See What Changed* goes on to [the end of the month](#the-end-of-a-month) when that's due. With some put off it says "2 left for later". "October has 4 more" when an earlier month of the last twelve does.
- What no transaction says, such as a typed total, can't be sorted here. A month with only that opens its transactions instead.

### Splitting a transaction

For a shop that sells more than one thing. The bank's amount stays; only what it was for is divided ([IMPORT.md](IMPORT.md#categories)).

- **Two blocks** in their groups' colors, as wide as their amounts, or the same while amounts are hidden.
- **The first part** is typed, or moved with the slider in round steps. The rest is the second part's.
- **What each is for:** any group or category. It starts with the transaction's own and what the month spent the most on in another group.
- *Split It* saves it. *Don't Split It* puts all of it in the larger part's category. A file can have a line with more than two parts; the page says that all but the first go to the second part.
- **In a month's transactions** it's one line, "Shopping and Toys". A list for one category has only its part, "Toys, part of it".

### The end of a month

The new design's [check-in](#check-in): the same dates, prices and saving, on two pages. It opens from the "+", from a sorted month, and from today's places for a check-in. When none is due, a page says when the next one is, with *Check In Now* and *Change the Last One*.

**What's left** is "November is over" and "3 things left", or "November so far" before its last day. A row for each account says what's known, with one button for what's left to do, or a check mark. Tapping the row opens its page.

| Account | Says | Button |
| --- | --- | --- |
| With transactions, none yet | "2.310 € on 31 Oct" | *Add File*: [the bank's files](#files-from-the-bank), in a sheet |
| With some to sort | "33 transactions, 5 to sort" | *Sort* |
| With no balance, or one they don't lead to | "33 transactions, off by 35,05 €" | *Look*: [the month's lines](#a-months-lines) |
| Savings, a home or belongings you type | "18.590 € on 31 Oct" | *Same*, which saves the same value with nothing added |
| A pension fund, a loan, or no value yet | "40.790 € on 31 Oct" | *Type It* |
| A wallet | "15 € on 31 Oct" | *Count*. A count after the month's end is enough, since cash can only be counted now |
| With trades | "2 trades, 120 € in cash" | *Looks Right*, which saves that as the broker's cash; *Look* for a deposit to add, or cash that's off |
| Prices | "All up to date" | *Look* when some couldn't be fetched |

- Transactions the app sorted itself need no look here; [a month's transactions](#a-months-transactions) show the new ones.
- An account that loses value has its estimate, and a check mark.
- Accounts valued from files are named under the rows when no file brought them up to date.
- *As of 30 Nov 2026* changes the day ([Check-in](#check-in), "Date").
- **See What Changed** saves the month. It works with things left, which keep the value they had.

**What changed** is the month as one page. The main plan works the day out first, with its progress, and the page can be closed meanwhile.

- **The day**, "21 March 2044", and "8 Mondays sooner than in October". That's the one place at a month's end that counts in Mondays. Under it is "You have 341.150 €, 3.652 € more than in October."
- **What moved it**, a block each: what you saved, what markets did, loans paid off, what went into your pension, and everything else. They add up to the change. One below zero says so by its name, "Markets took".
- **How the day moved** each month, as on [How it's going](#how-its-going).
- **What stood out:** the group furthest over its budget, the one with the most left, and the milestones reached since the last check-in. Within a twentieth of a budget nothing stands out.
- An earlier month says that the day stays as it is. Without a plan it says what one would add.

### The Settings page

What the gear opens in the new design, and the Settings window on the Mac. The same [settings](#settings), with the ones changed most on top.

- **Switches:** *Hide amounts*, *Ask for your face* ([the app's lock](#the-apps-lock)), and *Remind me when a month ends*, the [monthly note](#notifications) with its day. On the Mac also *Show the day in the menu bar* ([the menu bar item](#the-menu-bar-item)).
- **Yours:** *Your devices* ([Sync & backups](#the-sync-screen)), *Categories and rules* ([below](#categories-and-rules)), *Paid every month* ([its page](#paid-every-month) in Budget), *You and your currency*, and [*Plus*](#plus). Each says what it's set to: "34 categories in 9 groups, 3 rules".
- **How it works:** *Notes*, *Prices* (with the days after which a value is old) and *Privacy*.
- **Getting your data out:** *Export as spreadsheets* (*Export as CSV…*), *Show the working* (*Export Calculations…*, which opens the plan) and *Go back to an earlier day*: the library's backups, each with what it was made before. Going back asks first, and copies the files as they are now.
- **The new design** goes back to the old one, and **About** has the version, the licenses and what's in the library's files.

A row that opens a page of the app closes Settings. On the Mac, where Settings is a window of its own, the app's window comes to the front.

### The app's lock

*Ask for your face*, a setting of the device that's off by default: "Each time you open the app". It's named after what the device asks for: your face, your fingerprint, or its passcode (on the Mac your password). When Face ID or Touch ID doesn't know you, the passcode works too.

- **Turning it on** asks once, so nobody turns on a lock they can't open. A device without a passcode has nothing to ask for, and says so.
- **When it asks:** at each launch, and on iPhone and iPad also each time you come back to the app. On the Mac, where the screen has its own lock, only at launch.
- **What shows meanwhile:** "Last Monday is locked", and *Open* to be asked again after a "no". On the Mac also in the Settings window and the menu bar item's panel. Sheets and what you typed in them are kept behind it. On iPhone and iPad the app switcher shows the app covered, so *Cover the app in the app switcher* shows on and can't be turned off meanwhile.
- **What it doesn't do:** it covers the screens, and doesn't encrypt the library's files. Widgets, notes and the day in the menu bar still show. Without a passcode on the device any more, the app opens without asking.

### Categories and rules

- **A card for each group** in its color, with its categories. Tapping a name opens its page: its name, its emoji, whether it's offered when sorting, and a group's color, which its categories share. It's saved when you leave. **+** adds a category to the group, and *New Group* a group.
- **Hidden** ones are listed apart. A hidden group hides its categories too. What's in them stays there.
- **Rules:** what *Always do this* remembered, by the words it looks for ([IMPORT.md](IMPORT.md#bank-statements)). The same rule of several accounts is one. A rule's page sorts the next transactions into another category, or forgets the rule. The transactions you have stay as they are.

### Splitting a transaction

For a shop that sells more than one thing. The bank's amount stays; only what it was for is divided ([IMPORT.md](IMPORT.md#categories)).

- **Two blocks** in their groups' colors, as wide as their amounts, or the same while amounts are hidden.
- **The first part** is typed, or moved with the slider in round steps. The rest is the second part's.
- **What each is for:** any group or category. It starts with the transaction's own and what the month spent the most on in another group.
- *Split It* saves it. *Don't Split It* puts all of it in the larger part's category.
- **In a month's transactions** it's one line, "Shopping and Toys". A list for one category has only its part, "Toys, part of it".

### Changing the budget

*Change* beside a month's budgets. The day you could stop is at the top and follows each step, as the bar with *Undo* and *Keep* does.

- **To spend, of what comes in, and what you keep,** for a month from now.
- **A row for each group with a budget**, with − and +: 10 a month at a time, 20 above 600, and holding one goes on. Under the name is what you usually spend, "523 € on average", or once it's changed what it was, "was 260 €". Going back to that amount ends the trial ([PLANNER.md](PLANNER.md#changing-a-budget)).
- **A group's categories** show when you tap its name, each with its own − and +, and *Not divided* for the rest of the group. Changing one changes the group by as much.
- **A cost that starts or ends**, such as a mortgage, is a line under its group. It's on top of the group's budget and has no steps.
- **Everything else** is what no group's budget is for.
- **No budget yet:** the other groups. *Add* gives one what you usually spend on it, or 10 a month to start from while that isn't known, out of everything else.
- **Big things ahead:** what the plan pays for once, "25.000 € in 2030, 480 € a month until then", which opens the whole plan. *Something Ahead…* adds one.
- Once you've stopped working, the budgets are the spending in retirement, without categories.

### A year of the budget

"2026 so far", with arrows to other years.

- **The same three tiles** for the year.
- **A row of cells for each group**, one for each month. The more was spent, the stronger the color, against the group's own largest month, so a row shows when and not how much. A row opens the group's page.
- **Kept each month** as bars, with "26% of what came in". A month where more went out goes down, in orange. A bar opens its month.
- **Year by year:** what came in as a bar with the part that was kept, the amount and its share. A row opens its year.
- **The savings rate** opens today's So far for the year.

### The Accounts screen

"What you have" is net worth today, with how much more or less that is than at the end of the month before the latest values': "3.652 € more than in October".

- **[Needs attention](#today),** under the figure and only while something does: accounts whose value is old, problems with trades, prices and exchange rates that are missing, and what two devices changed that only you can decide. What stands in the plan's way is on the Plan screen, and so is the library's own state, such as a file that can't be read.
- **Now: a block for each part** (Tracker's `WhatYouHave`): the home less its mortgages ("Home, your part"), belongings, investments, pension, gold, crypto, and cash less what's owed on cards. A part with one account opens it, and others list theirs. Under the blocks is how much of it the plans count on ("186.550 € of it can pay for a life without work"), and what's owed on loans, which no block takes off. A part that owes more than it has, such as cards above cash, has no block and is named there too.
- **On budget, then off budget,** each with its total and what that means ([ACCOUNTS.md](ACCOUNTS.md#on-and-off-budget)). A row is an account's emoji, name, institution, value, and its change since the same month's end. A clock marks a value that's too old. Closed accounts fold away under them.
- **How it's spread, prices, money in and out** open today's pages.
- **Over time:** the parts one on top of the other over the last ten years, each month's end or every third one's in a longer history. Under the chart are what each part has and its change in a year. A part that owes more than it has takes no height.
- **What changed this year:** what you saved, what markets did, what was paid off on loans and mortgages, and everything else, such as belongings' lost value. They add up to net worth's change since 31 December.

### An account's page

What tapping an account opens in the new design (`AccountPage`).

- **On its color:** the emoji, the name, what it's worth in its own currency, the same in the library's when that's another one, and its change since the month before: "32 € more to pay than in October" for a debt. A closed account says when it closed. A stale one says under the card when its last value is from.
- **On budget**, a switch, for an account that keeps bank transactions (`AccountKind.keepsBankLines`). Under it is what that means: "What goes in and out counts toward your month", or "It counts toward what you have and your date. Money you move here counts as kept." Other accounts say only what they count toward. Closed months stay as they were.
- **Its six latest transactions**, whatever their month, and *All 7 Transactions*: a page of theirs by day, with a search. An account without any shows its last twelve months as bars instead, the latest one solid.
- **What it holds, for an account with trades:** what you paid and how much it grew, with this year's dividends; a block and a row for each holding, "1.000 at 98,65 €" and "up 33%"; and its five latest trades. *All 24 Trades* opens today's details, and so does a trade that needs a look.
- **One main button:** *Add a Trade* for an account with trades, *Type the Balance* for one whose values are typed, else *Add a File…*. A closed account has none.
- **Everything about it** opens today's details ([Accounts](#accounts)): every value, editing, closing and deleting.

### One holding

What tapping a holding opens.

- **On its color:** an emoji and color by what it's mostly in (shares, bonds, gold, crypto, property), its name, what it's worth, and its kind and ticker.
- **"You're up 24.450 €"**, since the year it was first bought, and its price since then as a line. The dotted line is what you paid on average, when both are in one currency. A split starts the line again, since the price before it was for another number of pieces.
- **Pieces, paid on average, the latest price** and, once the plan has a tax on investments, the tax if you sold all of it.
- *Add a Trade*, *Set a Price…* and the holding's trades.

### Adding a trade

- **What it is:** buy, sell, dividend, money in, money out, interest, a fee or a tax.
- **The top** says what you pay or get, with the fee and at the day's exchange rate, and how many pieces you have afterwards.
- **What**, for a buy, a sale or a dividend: the holding the page was opened from, else the one bought last. *Something New…* adds one.
- **Pieces** in a field, with a slider for a rough number: up to about four times the last purchase, or all you hold for a sale.
- **The day, the price that day** (the latest known one until you type another) **and the fee.** A buy, a sale, a fee or a tax can be paid from another account, or into one ([TRADES.md](TRADES.md)). It starts as the last purchase was.

### Typing a balance

*Type the Balance* on an account's page. It saves the same value as *Update Value…* ([ACCOUNTS.md](ACCOUNTS.md#typed-values)).

- **The balance** (*Still to pay* for a debt) and what moved since the last value, each in a field with a slider under it. The field takes any amount, and the slider is for a rough one: an eighth of the last balance either way, in round steps.
- **The top** shows the balance as it's typed, and how it differs from the last one.
- **What that leaves:** "So the markets did +260 €". For savings it's what moved between your accounts.
- **The day**, today to start with. It says when saving replaces a value or moves the opening date.
- **The last twelve months** as bars, with what's typed as the last.

### Adding an account

*An account* in the "+", as a sheet.

- **What are you adding?** Ten tiles, each with whether it's on budget: everyday, savings, a card, cash (a [wallet](ACCOUNTS.md#the-wallet)), shares and funds, a pension fund, a home, a loan, gold, crypto. *Something Else…* opens the whole form ([Accounts](#accounts)), and *Start from a File…* the import.
- **Then its name, bank, currency and what it's worth.** Without a name it gets its kind's, such as "Savings". A loan asks whether it's on the home, which makes it a mortgage. Savings, a wallet, a pension fund, a home and a loan start with a typed value, and shares, gold and crypto with their files; either can be switched.
- *Add It* saves the account with its first value and opens its page.

### What if

Six things many people wonder about, as tiles: a four-day week, another child, a year off, renting out a room, a better-paid job, an inheritance ([PLANNER.md](PLANNER.md#what-if)). Each says what it changes ("from 2028, 20% less pay"), the month you could stop with it, large, and how far that is from without it ("3.2 years later"). The days come one after the other, a second or so each.

- Tapping a tile tries it, on top of what's being tried already. It then has a border and says *In*, and tapping it again takes it out. A plan saved with an idea shows it as in, with the plan's own amounts.
- An idea that doesn't fit isn't there: one about pay without work to come, or another child after 50.
- *Something Else…* opens the page below.

### Something ahead

One thing you'll pay for, from What if or the "+". The top says what it does to the day: "11 Mondays later. You'd stop on 6 June 2044."

- **What it is:** one of ten emojis, and a name. Until you type one it has the emoji's, such as "A small boat".
- **Once or every month**, how much, and the year, with your age then. Both amounts start in proportion to the plan's spending; once goes to about five years of it.
- **Try It in Your Plan** makes it the change being tried and goes back to Plan. Nothing is in the plan before that. It goes in as a one-off event or as a spending line on top of the budgets, and keeps its emoji.

### Your life ahead

Who pays for your life, in up to three parts ([PLANNER.md](PLANNER.md#a-life-in-three-parts)): "Work pays · 17 years", "Your money pays · 12 years" and "Pensions help · 28 years", each a card in its color.

- **A month of it as it starts:** "4.030 € comes in each month, 1.030 € of it is kept."
- **What happens in it**, by date: an emoji, a name, what it does ("25.000 € once"), the year and your age then.
- It follows the change being tried. *Everything in the Plan* opens today's Ahead, where each of these is edited.

### A month once you stop

"A month at 60. In 2048, 2.030 € goes out." A slider picks the age, from when you stop to the plan's end.

- **Who pays:** a bar and a line for each of pensions, other income and your money.
- **What it's for:** a block for each group, which opens the group's page. *Everything else* is what no line of the plan is for, and opens today's Ahead.
- **What's left by then**, in a middling future and if markets go badly, which one in ten futures is worse than. It's from the plan's results, so it leaves out a change being tried, and says so.

### Plans side by side

A card for each plan, yours first with a border: the day you could stop, a strip of the three parts of the life it gives, each as wide as it's long, and "1.103 € kept a month, stops at 55".

- **The day** is worked out when the page opens, one plan after the other, for those without one that's up to date. A plan that can't run says so, and opens to show why.
- **Use This Plan** makes it the one every screen shows. While a change is tried it waits, since the change is to the plan you have.
- Tapping a card opens today's Ahead for the plan, with its name, *Delete* and everything in it. **Copy Your Plan** makes another one to change. A second plan comes with [Plus](#plus).

### Pick your own date

The age you'd like to stop at, and what that takes ([PLANNER.md](PLANNER.md#picking-a-day)). It starts five years sooner than the plan: "Stop at 50, in 2038, sooner than 2044".

- **When it isn't sure enough**, each way on its own, as a card: spend less a month, for good; bring in more a month until then; have more today; or change nothing, with the futures it works in. One that can't be enough isn't there.
- **When it is**, how much more a month you could spend, for good.
- It follows the change being tried, and changes nothing itself.

### How sure

- **A hundred futures** as cells: "It works in 90 of 100 futures". The orange ones are those where the money runs out, with the typical age it does. It's for the day at the top, so it's close to the level the plan asks for. When no day is sure enough it's for the last day tried.
- **It has to work in**, from 60 to 98 of 100: the plan's confidence.
- **Spend 10% less after bad years:** the plan's flexible spending, with the day it would give.

### Shares and bonds

A mix until you stop and one after, as blocks, each with a slider for its shares in steps of 5. After follows until, until it's set to something else. The rest of the mix keeps its proportions. Under each: a typical year, and a bad one, which one year in twenty is as bad as. Then what you hold today and how much to move to match. Changes the plan makes at an age are listed, and *Change Each Kind of Asset* opens today's target mix.

### How it's going

- **The day, and what it was** in the first month of the year: "In January it was 15 August 2044". A change being tried doesn't show here.
- **A bar for each month** from where the day was to where it went. Sooner goes down.
- **The months**, latest first: the day, and what the app knows changed with it: the plan, the app's calculations, and the larger of what you added and what markets did. A month from before answers had a day is left out. With one month there's nothing to compare, and it says so.
- **Milestones:** the last two reached, the next with how far there, and two after it.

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
- **Mac layouts.** A Mac window can't be smaller than the minimum size of its content, so every page's content scrolls, and what's pinned to a page scrolls when there's no room (`OverflowScrollView`). The window's minimum is a fixed size rather than measured through the content (`FixedMinimumSize`). Tables on a scrolling page are as tall as their rows (`PageTable`, also on iPad for the plan debugger), so the page scrolls them; a `Table` is used only as a whole page (Instruments, the import's columns). [App/README.md](../App/README.md#design-system) has the details.
- **Folders.** `App/Sources/` holds `App`, `Stores`, `Navigation`, `DesignSystem` (colours, number formats, spacing, amount text, cards), `Components/Charts`, `Features/<Feature>` (Today, SoFar, Accounts, CheckIn, Plan, Import, Settings, Onboarding, Library, Journey) and `Preview`. [App/README.md](../App/README.md) describes them and the stores' APIs.
- **Chart components**, reused everywhere: `NetWorthChart`, `FanChart`, `IncomeStackChart`, `WaterfallChart` (a headline and change bars), `BreakdownBars`, `Sparkline`. Their values, value scale and time span are Tracker's, tested on Linux; the layout in points (ticks, marker labels) is worked out in the app without SwiftUI.
- **The strips.** So far's years are one strip (`PlanCardStrip`): it scrolls, chooses a card and scrolls it into view, fits the money scale to the money between the screen's edges (Planner's `PlanStripScale`), and follows the pointer or a held finger for the read-out. The strip says where its cards are and what part of it is on screen (`PlanStripWindow`); Planner's `StripFit` treats the cards' lines as one graph and picks their values there, interpolated where the screen's edges cut them, falling back to the whole lines of the cards on screen when none has a point between the edges. The cards place their graphs alike (`PlanStripPlot`) and label their gridlines alike.
- **Previews.** Every screen has SwiftUI previews built from the made-up example library of the tests, which the app bundles.
