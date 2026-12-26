# Planner

## What it answers

**Can I retire yet?**

- **Yes**, if retiring today succeeds in at least your chosen share of simulated futures. The default is 90%.
- **Not yet**, otherwise. The planner then gives the earliest age and year at which a plan reaches that share, and the chance of success if you retired today.

Alongside the headline, it shows:

- **What retiring today would need.** The plan assets that would make retiring today succeed in your chosen share of futures, with the extra money in what you can draw now, and what you have as a share of it: "58% of what you'd need to retire today". It comes from the same simulation as the chance of retiring today, so it reaches 100% exactly when the answer turns to yes (see [Assets needed to retire today](#assets-needed-to-retire-today)).
- **What you could spend.** The highest yearly spending in retirement that still reaches your confidence level at your target retirement age.
- **Chance of success against retirement age.** A curve showing what each extra year of work buys you.
- **Portfolio over time.** The median, with a band from the 10th to the 90th percentile.
- **Income by source for each retirement year**: withdrawals, work, pensions, other income and windfalls, with the taxes on investments, on wealth and on withdrawals from pre-tax accounts.
- **Why failing runs fail**, for example: "runs out at 55, while the pension fund can't be drawn until 60".
- **With flexible spending**, how often and how far spending is cut ([Flexible spending](#flexible-spending)).

[PROGRESS.md](PROGRESS.md) covers how the answer and your actual numbers develop over time: the answer at each check-in, saved baselines, and actual against projected.

## The model in brief

The planner is deliberately simple: every number it uses is one you can see and check, and every year can be worked out by hand ([Calculations](#calculations)). It doesn't model tax law. You enter income from work, pensions and other income **after tax**, two tax rates for your investments, and optionally a rate of its own for each pre-tax account; the research behind the earlier, detailed tax systems is kept in [research/tax](research/tax/).

- **Today's money.** Amounts are in today's money (real terms), in the library's base currency. Returns are real. Inflation matters only for one thing: what you paid for your investments stays in the money of the day you paid it, so the part of a value that's only inflation counts as gain when sold.
- **Yearly steps**, from the day after the check-in the plan starts from to the end of the calendar year its end age (95 by default) is reached in. The first year is the part of the year after the check-in: its income, spending, contributions, wealth tax and returns are scaled to the days left. A year's cash moves in the middle of it, between two halves of the year's return.
- **Money grouped by when it can be drawn.** *The money you can draw* holds every account available at any age. An account available only from a later age (`availableFromAge` in the account file: a pension fund from 67, say) is locked until the birthday at that age, then joins the money you can draw. Locked money keeps its own mix and isn't wealth-taxed until it opens.
- **Two taxes, and pre-tax accounts.** One rate on investments (`tax.investmentRate`) taxes the gain part of what's sold and, every year, the income your investments pay (their income yield). A plan without it runs as if investments weren't taxed (0%), with a warning (`planner.noInvestmentRate`), so a new plan gives an answer before you've looked up your rate. An optional wealth tax (`tax.wealthRate`) taxes the money you can draw above an allowance. An account with a tax on withdrawals (`withdrawalTaxRate` in the account file: 0.2 for a traditional 401(k), say, or 0 for a Roth IRA) is pre-tax money: every amount taken from it pays that rate, in place of the rate on investments, which taxes neither its gains nor its income yield. Every plan taxes the same account alike.
- **Deterministic and Monte Carlo runs.** The deterministic run grows each group of accounts by its mix's median return every year: the typical year, not the average one, which for a volatile class compounds far ahead of any typical future (crypto at a 0% median and 70% volatility averages +16.6% a year). The Monte Carlo simulation repeats the same steps 2,000 times with random returns.

## The yearly step

```
for each year from the start to the end age:
  accounts available from this year's age join the money you can draw on the birthday (pre-tax ones as
       groups of their own): at once when that's the year's first simulated day, else after the sale below
  taxes due: wealth tax = wealthRate × max(0, money you can draw − allowance) × share of the year simulated
                          (accounts that open during the year count for the part of it after the birthday)
             income tax = last year's investment income × investmentRate
  with flexible spending: level ← the guardrails rule (this year's withdrawal rate against the first year's)
  rebalance: each group of the money you can draw to the target mix of this year's age, locked accounts
             to their own (no tax)
  returns: every class earns half this year's return; what was paid shrinks by half this year's inflation
  in the middle of the year:
  cash = income from work, pensions and other income (after tax) + windfalls
       − spending (while working, or in retirement × phase factor × level) − one-off expenses
       − contributions into accounts out of the pay − wealth tax − income tax
  contributions go into their account: the money you can draw at its target mix, a locked account at its own mix
       (one paid on top of the pay too, without coming out of the cash: it's income of the year)
  if cash ≥ 0: invest it in the taxable money you can draw, at the target mix of this year's age
  if cash < 0: sell the same share s of each group of the money you can draw, every class alike:
       taxable money: tax tᵢ = investmentRate × g, with gain share g = 1 − what was paid / value
       a pre-tax group: tax tᵢ = its withdrawalTaxRate, on the whole amount
       s = need / Σ valueᵢ × (1 − tᵢ), at most 1;  sold = s × Σ valueᵢ
       withdrawal tax = s × Σ valueᵢ × tᵢ over the pre-tax groups
       (with flexible spending, a shortfall first forces spending down as far as the floor)
       if it can't be covered: this run fails; record the year and why
       in a year accounts open during: the need × the part of the year before the birthday is sold this way
       from the money open until then; then they open, and the rest of the need is sold from all of it
       (with flexible spending, each part can force down its days' share of the spending above the floor)
  investment income = the taxable money you can draw × each class's income yield; taxed next year;
                      it adds to what was paid
  returns: every class earns the other half of this year's return; what was paid shrinks by the other half
           of this year's inflation (gains are taxed in money of the day)
```

Without pre-tax accounts there's one group, and the sale is the familiar sold = need / (1 − investmentRate × g).

- **The middle of the year.** A year's pay, spending and taxes are spread over it, so the plan moves all of a year's cash at its middle: half the year's return comes before it and half after. Half a year's return is the square root of the year's: of each class's in a Monte Carlo run, of the mix's median growth in the deterministic run (the mix as it's held then, so money that opened during the year grows on with what it joined). The wealth tax and the flexible-spending rule look at the money at the start of the year. A part first year moves its cash at the middle of the days left.
- **Sales** take every class of the money you can draw in proportion, so the mix stays as it was; what was paid shrinks in proportion too. The gain share is that of the taxable money you can draw as a whole, so holding cash can't dodge the tax on equity's gains. With pre-tax accounts, each group gives up the same share, so a sale never favours one kind of money: the net from a sale is s × Σ valueᵢ × (1 − tᵢ), and each year can still be checked by hand.
- **Pre-tax money** (an account with `withdrawalTaxRate`) pays its rate on every amount taken from it and no investment tax: its gains and its income yield grow inside it, as a locked account's do. Accounts with the same rate and the same opening age are one group; once open, a group is part of the money you can draw (for the wealth tax, the target mix and sales) but keeps its rate. A locked pre-tax account keeps its rate after it opens, and counts at its value after that rate when a failure is checked for [locked money](#the-portfolio).
- **The year locked money opens.** It opens on the birthday, so it can't pay for the days before it: the year's need (the cash below zero) is split by days. The part before the birthday is sold from the money open until then, and a shortfall there fails the run as a bridging problem, or with flexible spending forces spending down, as far as the floor for those days: each part of the year can give up its days' share of the year's spending above the floor, so the days before the birthday aren't paid for by cutting the days after it. The part from the birthday on is sold from all the money you can draw, the opened accounts included. A year with cash to invest just opens them. The wealth tax counts them for the part of the year after the birthday. Born on 2 July, with 5,000 to draw in the middle of the year you turn 60, a fund that opens at 60 and 9,500 a year to pay: the 4,750 before the birthday comes from the 5,000, the 4,750 after it from the 250 left and the fund. With 4,000 left the run fails that year, 750 short while the fund was still locked.
- **New money**, from savings or a contribution, costs what it's worth: it raises what was paid by its amount.
- **Rebalancing isn't taxed.** It's a simplification: in a taxable account a rebalancing sale realises gains. Since what was paid is tracked for the money you can draw as a whole, rebalancing doesn't change the share of gain in later sales either.
- **Investment income** (dividends and interest) is part of each class's return, not on top of it: a class with a 5% return and a 2% income yield grows 5%, of which 2% is paid out and reinvested. It's taxed every year at the investment rate, paid the following year, and, reinvested, it adds to what was paid, so it isn't taxed again when sold. A class without an income yield is taxed only when sold: an accumulating fund. Locked and pre-tax accounts' income isn't taxed: it grows with them.
- **Events** have a year (or an age) and optionally a month (`month`, 1 to 12), not a day. Only the year the plan starts in uses the month. An event that has happened is in your accounts' values already, so the plan must not count it again: one in a month that ended by the start date is left out, with a warning to remove it (`planner.eventBeforeStart`), and one in a later month counts in full. Without a month the plan can't tell, so an event in that year counts in full after the start date, with a warning once the year is under way (`planner.eventInStartYear`); so does one in the month the plan starts in, when the start isn't that month's last day.
- **Debts** the plan counts (a credit card, a loan not left out of the plan) are paid off from the money you can draw at the start, with a warning (`planner.debtIncluded`): the taxable money's cash first, then the rest of it in proportion, then the pre-tax groups open today, the same share of each, after its tax on withdrawals. The taxable investments sold realise their share of the gains (g, as in a sale): the tax on them, at the investment rate, is due with the first year's taxes, as last year's tax on investment income is, and counts in that year's tax on investments. The tax on what's taken from pre-tax groups counts in the first year's tax on withdrawals (so the taxes per year, `PlanResults.taxes`, which the chapters' average tax reads, and the lifetime taxes include it) and is taken off the plan assets (`PlanStart.planAssets`). It was paid at the start, not from the first year's income, so the income per year by source (`PlanResults.income`) leaves it out of the taxes that income pays (`YearDetail.debtWithdrawalTax`). What the money you can draw can't cover is left out, of the plan assets too, and the warning says so. So the plan assets are what the groups hold, and the readiness and the assets-needed search are measured against that. A baseline and the fan start from the plan assets as the tracker values them (`PlanStart.trackedAssets`), so they compare with your history.

## Plan file

`plans/<id>.json`. The example is made up: the example library's `base` plan, with flexible spending, a target mix and the current default returns. Keys are shown in reading order here; the app writes them sorted. Only `id`, `name`, `retirement` and `spending` are required: every other section can be left out, and then takes its defaults.

```json
{
  "id": "base",
  "name": "Base case",
  "retirement": { "age": 55 },
  "endAge": 95,
  "tax": { "investmentRate": "0.26", "wealthRate": "0.002", "wealthAllowance": "5000" },
  "work": [
    { "name": "Employee", "from": "2026-01-01", "until": "2028-12-31", "netIncome": "40000", "realGrowth": "0.01" },
    { "name": "Self-employed", "from": "2029-01-01", "until": "retirement", "netIncome": "48000" }
  ],
  "spending": {
    "working": "36000",
    "retired": "36000",
    "lines": [
      { "id": "groceries", "working": "6000", "retired": "6000" },
      { "id": "travel", "working": "3600", "retired": "6000" },
      { "id": "childcare", "group": "children", "name": "Childcare", "working": "4800", "retired": "0",
        "from": "2027-09-01", "until": "2030-08-31" }
    ],
    "phases": [ { "fromAge": 75, "factor": "0.9" }, { "fromAge": 85, "factor": "0.8" } ],
    "flexible": { "enabled": true }
  },
  "pensions": [
    { "name": "State pension", "fromAge": 67, "perYear": "14000" },
    { "name": "State pension from previous country", "fromAge": 67, "perYear": "4800" }
  ],
  "income": [
    { "name": "Part-time", "from": "retirement", "untilAge": 60, "perYear": "18000" }
  ],
  "contributions": [
    { "account": "fondo-pensione", "perYear": "5000", "until": "retirement", "onTopOfPay": true }
  ],
  "events": [
    { "name": "Inheritance", "age": 62, "amount": "150000", "probability": "0.8" },
    { "name": "New car", "emoji": "🚗", "year": 2031, "amount": "-25000" }
  ],
  "portfolio": {
    "start": "latest-check-in", "unrealizedGainShare": "0.2",
    "targetMix": { "equity": "0.8", "bonds": "0.2" },
    "targetMixByAge": [
      { "fromAge": "retirement", "mix": { "equity": "0.6", "bonds": "0.4" } },
      { "fromAge": 75, "mix": { "equity": "0.4", "bonds": "0.6" } }
    ]
  },
  "assumptions": {
    "inflation": "0.02",
    "returns": {
      "equity": { "medianReal": "0.05", "volatility": "0.17", "incomeYield": "0.02" },
      "crypto": { "medianReal": "0", "volatility": "0.7" }
    }
  },
  "simulation": { "runs": 2000, "seed": 1, "confidence": "0.9" }
}
```

Every field, its default and allowed range, and the error or warning a value out of range gives: [plan.schema.json](schema/plan.schema.json). The sections below say how the plan uses them. (The `income` and the childcare above aren't in the example library's `base` plan.)

### Work, pensions and other income

- **Work** (`work`) is what the plan's search moves: every phase stops the day work stops, whatever its `until`, and retirement spending starts then. `netIncome` is a year's pay in `netIncomeYear`, or in the phase's first year when that's later, and `realGrowth` raises it each calendar year after. The app writes the year when you enter a pay. Without one, the pay is that of the year of the check-in the plan starts from: the first check-in of a new year then takes a year's raise out of the plan until you enter the new pay, and the answer comes a little later. Phases don't overlap: one that starts while another still runs is an error (`planner.workOverlap`), and a phase until retirement runs until work stops. A phase added in the app ends the one running on its first day the day before, unless that one runs on past the new phase's end; then the two overlap until you change one.
- **Pensions** (`pensions`) pay from the birthday at their age to the plan's end, retired or not. The first one paid ends the bridge.
- **Other income** (`income`) is everything else that pays after tax: rent, a side business, an annuity, or part-time work once the main job stops (coast or barista FIRE). It pays from the birthday at `from`, or from the day work stops when `from` is `"retirement"`, to the day before the birthday at `untilAge` (the plan's end without one), retired or not, and keeps its value in real terms. Unlike work, retiring doesn't stop it, and "from retirement" moves with each retirement age the search tries: part-time work from retirement until 60 starts whenever the main job stops. Unlike a pension, it ends no bridge and starts no chapter, and the coast point doesn't wait for it. Results show it as `IncomeKind.other`.
- **Contributions** (`contributions`) go into an account every year until `until` (the day work stops, by default and at the latest) or once, in a year. One comes out of the year's money, as spending does: right for money you pay in yourself from your take-home pay. One with `onTopOfPay: true` is pay that never reaches your bank account, such as what an employer pays into a pension, or TFR: the plan counts it as income from work in the year it's paid (`IncomeKind.work`, `contribution-<index>`), so it's saved on top of what take-home pay less spending saves, as the tracker's savings rate counts what's paid into pensions ([PROGRESS.md](PROGRESS.md#money-in-and-out)). It's paid with the pay: a yearly one over the days a work phase is in force, a one-off in a year with such a day; one with no work phase in its years is left out, with a warning (`planner.contributionWithoutWork`). The plan's own saving and savings rate while working count it in the pay and in the saving (`PlanDocument.workingSaving(on:)`).

### Spending lines

`spending.working` and `spending.retired` are what the plan spends a year. `spending.lines` say what it's for: usually one line for each group of categories ([IMPORT.md](IMPORT.md#categories)), with an amount while working and one in retirement (Model's `PlanSpendingLine`).

- **A line without dates is a part of the totals,** so it changes no result: a plan gives the same answer with and without it. What the lines leave of a total is **everything else** (`PlanSpending.rest(_:)`). Lines that add up to more than the total are a warning (`planner.spendingLinesAboveTotal`), and the total counts.
- **A line with a `from` or an `until` is on top of the totals** while it's spent: childcare for three years, or a mortgage that ends in 2045. It costs its `working` amount on the days before work stops and its `retired` one after, by the days of the year it's spent on. Phase factors and flexible spending leave it as it is, since a mortgage payment doesn't shrink with age or with the markets. The guardrails count it in what's drawn.
- **On a date,** a plan spends `PlanSpending.total(_:on:)`: the total and the lines with dates spent then. The savings rate while working, the crossover, the coast age and the plan at the pace use it. The sustainable spending and the milestones are about `retired`, without the lines with dates.
- **Changing a line** moves the totals by as much (`PlanSpending.set(_:)`), so everything else stays as it is, and giving a line an end takes it out of the totals. To say what a part of the totals is for, a line is added without changing them.
- **A line** is known by its `id`: its group's, or its own with the `group` it's part of, so a group can have a line that ends beside one that doesn't. `categories` says how `working` divides between the group's categories. A line apart from the library's groups can have a `name` and an `emoji` of its own, which its group is then shown with (`LibrarySettings.category(_:in:)`).
- **A debt the plan counts** is paid off at the start (`planner.debtIncluded`), so its payments don't belong in the plan's spending: leave the debt out of the plan, or its payments.
- **Between devices,** changes to different lines both stay, and of two lines added with the same `id` the later one is dropped. When two devices each change a line, both changes stay, but the totals each of them wrote differ, and the app asks which one is right.

**The month's budget** (`PlanDocument.monthBudget(for:accounts:birthDate:)`) is a twelfth of each group's lines and of everything else, to the cent. A line with dates counts in the months whose 16th it's spent on. Once work has stopped it's the spending in retirement. A plan without lines has no budget. When a check-in records the main plan's answer, the budget of the last month it closed is kept with it ([PROGRESS.md](PROGRESS.md#the-budget-month), `Library.budgetToKeep(for:on:)`), so changing the plan later doesn't change a closed month.

### The portfolio

The plan starts from the check-in it names, or else from the latest value of any account, also one brought up to date since the last check-in, valued by the tracker in the base currency, exactly as net worth is. Accounts count unless they're left out (`includeIn.plan: false` on the account, `portfolio.exclude` in the plan) or closed. Each account's value goes into the money you can draw or, with an `availableFromAge` above your age on the start date, into the group of accounts available from that age. A pre-tax account (`withdrawalTaxRate`, from 0 to 1; outside it is an error, `planner.withdrawalTaxRate`) goes into the group of pre-tax accounts with its rate and its opening age, drawn from now when it has none. A debt's rate is ignored: plans don't draw on a debt.

- **The mix** comes from the holdings' instruments, or from the account's `assetClasses` for a balance. A balance without an asset mix counts as cash, with a warning (`planner.noAssetMix`).
- **What was paid** comes from the positions' recorded `costBasis` (converted at the start date's rate), from `unrealizedGainShare` where none is recorded (without either, the whole value counts as gain, with the warning `planner.unknownCostBasis` unless the value is a rough amount from first launch, which has no purchase to record), and is the value itself for cash and for locked accounts: what a locked account holds on the start date isn't taxed as gain once it opens; what it earns after it is. Pre-tax accounts' gains are never taxed, so what was paid for them doesn't matter.
- **The assets-needed search** adds money only to the taxable money you can draw now, and takes it from all the money you can draw now, pre-tax groups open today included, in proportion ([Assets needed to retire today](#assets-needed-to-retire-today)).
- **With nothing held yet**, savings go into cash.

## Returns

- **Assumptions per asset class.** Each asset class has an expected **real** return, net of fund costs, and a volatility. A correlation matrix links them. The defaults are editable; examples are equity–bonds 0.1 and equity–crypto 0.4.
- **Mean and median.** Each year's return is log-normal, so a volatile class's typical year is well below its average one. The return can be given either way: as its mean (`real`, the arithmetic average) or as its median (`medianReal`, the typical year). With gross mean A = 1 + mean, gross median g = 1 + median and volatility σ, g = A² / √(A² + σ²), so A = √((g² + √(g⁴ + 4g²σ²)) / 2). A class held alone compounds at about its median, which is why it matters: a class with a mean of 0% at 70% volatility has a median of −18% a year, and rebalancing back into it every year drags the whole portfolio down. A mix of classes rebalanced every year compounds at about the mix's own median, (1 + μ) / √(1 + σ² / (1 + μ)²) − 1 with the mix's mean μ and variance σ² (from its classes' means, volatilities and correlations; a log-normal approximation, `Planner.growth(of:assumptions:)`). That is above its classes' medians weighted: classes that don't move together even out, and rebalancing between them turns part of their volatility into growth. So a volatile class given by its median adds to a mix's growth through its mean: in the example library's mix, 31% of crypto at a 0% median and 70% volatility adds about 2.5% a year to the typical year, though held alone it adds nothing. Lower its volatility, or give its mean, to plan with less. A return is written with the key it was given by, never both: a plan that gives both doesn't open.
- **The defaults** are given by their median, the typical year, with the mean it implies: equity 5.0% at 17% volatility (a mean of 6.3%), bonds 1.5% at 6% (1.7%), cash 0.5% at 1% (0.5%), gold 1.0% at 15% (2.1%), crypto 0% at 70% (16.6%). No income yields: by default investment income counts as growth, taxed when sold.
- **Where they come from.** Long-run world history, from one source: the real returns compounded since 1900 in the Dimson–Marsh–Staunton *Global Investment Returns Yearbook* (UBS, 2025 and 2026 editions), each rounded down to the half percent: world equities 5.2% a year, world bonds 1.7%, bills 0.5% (for cash), the real price of gold 1.3%. A return compounded over many years is the median of the yearly returns, so these are medians. Crypto has no long history, so its median stays 0%.
- **Placeholders to review, not forecasts.** History is one draw and needn't repeat: US equities alone compounded 6.6% a year, the countries that did worst much less, and forward-looking estimates from large asset managers are often lower, 3–5% real for equities. Change them under *Assumptions* in the app, or in the plan file.
- **Income yield** (`incomeYield`): the share of the value a class pays out as income each year (equity dividends, bond interest), taxed every year at the investment rate. It's part of the return, not extra.
- **A warning** (`planner.lowMedianReturn`) names a class the portfolio holds whose median is below −2% a year.
- **Monte Carlo** draws correlated log-normal returns for all classes every year (through the Cholesky factor of the correlations). **The deterministic run** grows each group of accounts (the money you can draw, each locked or pre-tax group) by the median of its mix every year, as rebalanced that year, so it runs where the middle of the Monte Carlo runs does; a mix without volatility grows each class at its own return.

### Safe withdrawal rates implied by the defaults

The share of the starting money that can be spent every year, fixed in real terms, in 90% of futures, with no tax, no pensions and nothing else: 200,000 runs of yearly log-normal returns as the planner draws them, the year's spending between two halves of its return (a script, not the engine: `tools/oracle/withdrawal_rates.py`; mixes rebalanced every year, equity–bonds correlation 0.1).

| Portfolio | Defaults | 30 years | 40 years | 57 years |
| --- | --- | --- | --- | --- |
| 100% equity | earlier (mean 4.5%, median 3.1%) | 2.7% | 2.1% | 1.6% |
| 100% equity | current (median 5.0%) | 3.5% | 2.9% | 2.5% |
| 70% equity, 30% bonds | earlier | 3.1% | 2.4% | 1.9% |
| 70% equity, 30% bonds | current | 3.8% | 3.2% | 2.7% |

The engine's sustainable spending gives the same rates (`WithdrawalRateTests`) for a plan whose check-in is on 31 December, so every year it simulates is a whole one; a check-in during the year makes the first year a part year, and the plan that much shorter. The familiar 4% rule comes from US history over 30 years at about 95% success; world history and longer retirements sustain less. With flexible spending (the defaults), the initial rate 90% of futures sustain without spending ever forced below the floor is about a fifth higher: 4.2%, 3.5% and 3.0% for 100% equity, 4.5%, 3.8% and 3.2% for 70/30.

## Target mix

Every year the plan rebalances the money you can draw back to a target mix: what you save goes in at it, withdrawals sell every class alike, and rebalancing isn't taxed. Rebalancing back to today's mix every year keeps whatever you hold today forever, a large crypto share included, so the mix is a choice the plan makes:

- **`targetMix`** is the mix from today, e.g. 80% equity and 20% bonds. Left out ("Today's mix" in the app), the money you can draw is rebalanced back to its own mix at the start.
- **`targetMixByAge`** changes it with age: a list of steps, each with a `mix` and a `fromAge`, an age or `"retirement"`. Each year's target is the mix of the **last step in the list that has started** by the age reached that year; before any has, `targetMix`, or the starting mix without one. The ages given as numbers must go up in the list; a `"retirement"` step can be anywhere in it.
- **`"retirement"`** starts in the year work stops, for every retirement age the planner tries (the scan, the earliest age, the sustainable spending each simulate a candidate age with its own schedule); for an age at or below today's, from the first year. Because the last started step wins, a numbered step later in the list overtakes it: with *60/40 from retirement, 40/60 from 75*, retiring at 76 keeps 40/60 from 75 on. Of two retirement steps only the later can apply.
- **The mix in force for a year** is the one the year's savings go in at and the money you can draw is rebalanced to before the markets move, so the year grows at it.
- **Accounts available later keep their own mix** until they open: what a pension fund holds is the fund's choice. Once open, they're part of the money you can draw.
- **Checked:** ages that don't go up (error, `planner.targetMixAges`), a step after the plan's end (warning, `planner.targetMixLate`), two retirement steps (warning, `planner.targetMixRepeated`), a mix with no share (an error for a step, a warning for `targetMix`, which then keeps the starting mix: `planner.targetMixEmpty`), and a mix that doesn't add up to 100%, which is scaled (warning, `planner.targetMixTotal`).

## Flexible spending

With spending fixed in real terms, the plan spends exactly the same every year whatever the markets do, and the portfolio absorbs every crash. Real retirees cut back after bad years. `spending.flexible` models that with a guardrails rule in the spirit of Guyton and Klinger, kept simple enough to follow by hand. It's off unless the plan has the section.

```json
"spending": {
  "working": "36000", "retired": "36000",
  "flexible": { "enabled": true, "cut": "0.1", "floor": "0.8", "upperGuardrail": "0.2", "lowerGuardrail": "0.2" }
}
```

The settings, `enabled`, `cut`, `floor`, `upperGuardrail` and `lowerGuardrail`, with their defaults (10%, 80%, 20% and 20%): [plan.schema.json](schema/plan.schema.json), `flexibleSpending`. `enabled: false` turns the rule off and keeps its settings in the file (the app's switch does this when a setting differs from its default; with only defaults the section is removed).

**The rule.** The *spending level* starts at 100% of the plan's spending. Retirement spending each year is the plan's `retired` × the phase factor in force × the level. Only retirement spending moves.

- **The draw** is what spending at the current level takes from the portfolio in a year: retirement spending at the level less the year's income from work and pensions. One-off amounts don't count, nor do contributions and taxes. Over a part year it's scaled to a whole year.
- **The withdrawal rate** is the draw over the plan assets at the start of the year (locked ones too), less last year's tax on investment income still to pay.
- **The first rate, WR₀**, is the rate in the first year retired throughout in which the portfolio pays something.
- **Each later retirement year**, the rate at the level reached so far is compared with WR₀. Above WR₀ × (1 + `upperGuardrail`), the level is cut by `cut`, never below `floor`. Below WR₀ × (1 − `lowerGuardrail`), a level below 100% is raised by `cut`, never above 100%. In between, the level holds.
- **When the money that can be drawn runs short** (say before a pension fund opens), that year's spending is forced down as far as the floor: what can be paid is paid, and the run goes on.
- **Success** is that the money lasts to the plan's end with spending never forced below the floor.

**A worked example** (`FlexibleSpendingTests`, no tax, no pensions): 100,000 in equity, retiring today with 4,000 a year, the defaults. The guardrails are 4% × 0.8 = 3.2% and 4% × 1.2 = 4.8%. The year's spending comes out in the middle of it: in year 1 the market's −36% is two halves of −20%, so 80,000 is left by the middle, 76,000 after spending and 60,800 at the end; in year 4, +125% is two halves of +50%: (54,000 × 1.5 − 3,200) × 1.5 = 116,700.

| Year | Plan assets at the start | Draw at the level so far | Rate | The rule | Level | Spending | The market that year |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | 100,000 | 4,000 | 4.00% | first rate | 100% | 4,000 | −36% |
| 2 | 60,800 | 4,000 | 6.58% | above 4.8%: cut | 90% | 3,600 | 0% |
| 3 | 57,200 | 3,600 | 6.29% | above: cut | 80% | 3,200 | 0% |
| 4 | 54,000 | 3,200 | 5.93% | above, at the floor | 80% | 3,200 | +125% |
| 5 | 116,700 | 3,200 | 2.74% | below 3.2%: raise | 90% | 3,600 | 0% |
| 6 | 113,100 | 3,600 | 3.18% | below: raise | 100% | 4,000 | 0% |
| 7 | 109,100 | 4,000 | 3.67% | within: holds | 100% | 4,000 | 0% |

**The searches use it.** Every run applies the rule, so the success by age, the earliest age, the sustainable spending (the plan's spending at 100% that reaches the confidence with the rule) and the assets needed to retire today all count a run as a success when it never falls below the floor.

**Results** (`PlanResult.flexibleSpending`, a `FlexibleSpendingSummary`, for the focus age): the share of runs with any cut, the share that fail, the lowest level reached in the median run and in a 10th-percentile run, the retirement years below 100%. The fan's years add the spending paid (`FanYear.spending`), and each year of a path its level (`YearDetail.spendingLevel`).

## Success, and the earliest retirement age

- **Failure.** A run fails in the first year in which the money you can draw can't cover what's needed. The failure is labelled *ran out* or *ran out while money was still locked away*. The second is a bridging problem, and the fix is different, so a failure gets that label only when an account still locked opens within the plan and would have covered what's missing until then (the year's shortfall and each later year's spending beyond income, in today's money); the result names the one that opens first.
- **Success rate.** The share of runs that never fail before the end age. A run whose numbers stop being numbers fails in that year rather than counting as a success.
- **Earliest retirement age.** The planner searches over retirement ages, using the **same random draws** for every age so the curve is smooth and comparisons are fair. The first age that reaches the confidence level is the answer. The success curve covers every age from today's to 75 (at least the plan's age); a quick scan (`AgeScan.headline`) evaluates every fourth age and refines around the answer.
- **Sustainable spending** is found by bisection to within 10 units of the currency, reusing each run's result: a run that succeeded at a higher spending succeeds at a lower one.

## The earliest Monday

The earliest retirement age is a birthday. **The earliest Monday** (`PlanAnswer.earliestMonday`, `PlannerOptions.solveEarliestMonday`) says it to the week: the first Monday on which stopping work reaches the confidence level. The app's full run looks for it, check-ins record it (`Headline.earliestMonday`), and `retire plan` prints it. It's left out when you can stop today and when no day up to the oldest age tried reaches the level.

- **Stopping on a day** is stopping on a birthday with another date: pay ends the day before, and pensions, income and accounts that open at an age still do so on that birthday (`AgeSchedule(model:retiring:)`). The age of that day is the one reached in its calendar year.
- **The search** starts with the year before the birthday the ages' search found, from the first Monday on or after each birthday, moves that year until its first Monday misses the level and its last one reaches it, and halves it to the week.
- **Only open runs are simulated.** When stopping on one day leaves at least as much cash every year as stopping on another, in the same mix (`AgeSchedule.isNeverWorse(than:spending:)`), a run that lasts with the second lasts with the first. Working longer does that whenever pay leaves more than retirement does, so most runs are settled by the year's two ends. Flexible spending settles none.
- **10,000 runs,** whatever the plan's `runs`. The week moves by a few weeks between seeds with that many, and twice as much with 2,000. The plan's seed is fixed, so the date only moves when something changed, but it isn't a forecast to the week. A quick estimate (`PlannerOptions.fast`) never says a week.
- **It can differ from the age.** The two use different numbers of runs, so the Monday can fall a little after the birthday at the earliest age, or more than a year before it.
- **Yearly rules** make steps at a New Year: flexible spending measures from the first year of retirement, and a mix that changes at retirement does so in the year work stops. With either, a later Monday can do a little worse than an earlier one, and the search finds one where the level is crossed.

### Comparing plans

`Planner.stopDay(of:library:near:)` finds the same day without the rest of a run: today, a Monday, or never (`StopDay`). It starts from a day that's likely close, such as the plan's own, and takes steps that grow until the level is crossed. Every plan with one seed meets the same futures, so the weeks between two plans' days say what a change is worth far more steadily than either day says when you'll stop.

### What a group costs in working time

`Planner.groupTimes(of:library:stop:)` answers "how much longer do I work to pay for eating out?" for each group of the plan's [spending lines](#spending-lines): it takes the group's lines out, and their amounts out of the totals, and finds the day you could stop then (`GroupTime`). `retire plan --groups` prints them. Each group is taken out on its own, so **the times don't add up to anything**, and a total is never shown: without two groups you'd stop sooner than either says, by less or more than both together. There are no times when you can stop today, or never.

### How sure a day is

`Planner.chance(ofStopping:plan:library:)` gives the share of the 10,000 futures the plan works in when you stop on a day, and the median age the money runs out at in the others (`StopChance`). For a plan that can never stop it's the last day tried. The app says it of 100 futures, rounded down.

### Shares until you stop and after

`StageMixes` reads and sets the shares of a plan's target mix for two stages. Until you stop it's the mix in force today, or what the money you can draw holds. After, it's the change from retirement on, or the mix in force at the age you stop: the same, unless the plan changes it at an age before. Setting the shares keeps the other classes' proportions of the saved plan, in whole percentages, with bonds when there's nothing else. A mix for after is a change `fromAge: "retirement"`, placed after the plan's changes at ages up to the one you stop at, and it goes when it's the same as before. `Planner.badYear(of:assumptions:)` is the return one year in twenty is at or below, by the approximation of [the typical year](#target-mix).

### What you usually spend

`SpendingHabits` is the average a month for each group of categories over the last year of closed months. A month counts when at least nine tenths of its spending is sorted and every account's spending is known, and there are no habits with fewer than three such months. They're used for two things:

- **The first budget** (`PlanSpending.divide(into:rest:)`). A plan without budgets, or with dated lines alone (`hasBudgets`), gets a line for each group, from what you usually spend, or from what you typed instead. The total while working becomes their sum. The total in retirement stays, divided the same way, and lines with dates stay too.
- **Finding a budget that isn't used** (`spareBudget(_:)`): the group with the most left in a usual month, or everything else, against what's usually spent outside the groups and not sorted, when that's at least a twentieth of its budget and a hundredth of all spending. A group with nothing spent on it, or with lines that start or end, is left out, and so is everything else in a plan without budgets, or when something was spent on a group that only has lines with dates. `countOn(_:)` lowers its budget to what you usually spend, and in retirement in proportion.

### Changing a budget

`PlanSpending` changes its lines without dates a step at a time, against the saved plan's: 10 a month, or 20 above 600, and the step nearest the saved amount is that amount, so going back gives the saved plan again.

- **A group** (`setBudget(_:of:from:)`) keeps the proportions between its lines and their categories. **A category** (`setBudget(_:of:in:from:)`), or the part of a group that no category has, moves the group's budget by as much. In both the total goes along, so everything else stays.
- **The spending in retirement** goes along while the two are the same, in the saved plan too. Where they differ it stays, also when a step makes them meet.
- **A group without a budget** gets a line when it's given an amount.
- **Retirement as you choose** (`setRetired(following:from:)`): every budget in retirement moves by as much as the one while working, or stays what it was in the saved plan.
- **Everything else** (`setRest(_:_:from:)`) moves the total alone.

### Trying a change

A change to a plan or a budget is tried before it's kept. `PlanTrial` holds the plan as it's saved and the draft with the change; nothing is saved until it's kept.

- **What it does** (`Planner.effect(of:library:before:)`): the day you could stop with each of the two, and the Mondays between them ("30 Mondays sooner"). Both use 10,000 runs, so a change that does nothing shows nothing. The saved plan's day can be the one its last full run found.
- **What's tried** (`PlanLevers.changes`): what the draft does differently, one by one: an age, pay, spending, an idea, a cost or an income, a mix, how sure it has to be. `undoing(_:)` takes one back and leaves the others.
- **When the saved plan changes meanwhile**, on another device for example, the trial moves onto it (`rebase(onto:)`): what the trial changed stays, everything else is the saved plan's, and where both changed one value the trial's counts. Items of a list are told apart by the first they have of an ID, a name, an account, a first day or age, and a year; two of the same, such as two events of one name, by their order. The totals of spending follow the lines of both: what no line is for is merged on its own. When something the trial changed is gone, such as a spending line, the trial ends.

### Ideas

`PlanDocument.ideas(start:birthDate:)` puts six things many people wonder about into a plan, one at a time (`PlanIdea`), so that the plan with and without each can be compared as any two plans are. The amounts are examples in proportion to the plan, to change once they're in.

| Idea | What it changes |
| --- | --- |
| Four-day week | 20% less pay from the second New Year after the start |
| Another child | 15% of the spending while working on top, for 18 years from the second New Year; offered until 50 |
| A year off | No pay in the fifth year after the start |
| Rent out a room | 15% of the spending while working as other income, for 15 years from now |
| A better-paid job | 10% more pay from the next New Year |
| An inheritance | Two years' spending while working, ten years after the start |

- **In the plan,** they're what you could have entered yourself: a line with dates, other income, an event, and work phases split where the pay changes, which grow on as before. Nothing else marks them, so an idea is found again by its line's `id` or its name; a phase carries it after its own ("Employee, Four-day week").
- **Taking one out** leaves the plan as it was without it, whatever else was put in before or after and whichever check-in the plan starts from by then, and joins the phases again.
- **An idea about pay** is offered only where there's work to change: nobody without work in 2028 gets a four-day week from then, and a year off has to be a whole year of one phase that started before it.

### Something ahead

`SomethingAhead` is one thing you'll pay for or get: once in a year, which goes into `events`, or every month from a year on, to the plan's end or a last year. A monthly cost goes into `spending.lines` on top of the totals, with a name and an emoji, and a monthly income into `income`. `add(to:start:settings:)` returns what it is in the plan (`Part`), which takes it out again. The line's `id` is none of the library's categories, or it would count as spending on that one. In the year the plan starts in, an event gets December as its `month`, so it's still ahead.

### Picking a day

`Planner.waysToStop(on:plan:library:)` answers "what would stopping at 50 take?" (`WaysToStop`; `retire plan date 50`). An age stands for the first Monday from that birthday. It gives the chance when nothing else changes, and then:

- **When that's less than the confidence level**, three amounts, each enough on its own: how much less a month to spend, now and in retirement, for good (neither goes below zero, and [lines with dates](#spending-lines) aren't cut); how much more take-home pay a month until that day, in every work phase; and how much more to have today, once, invested at the target mix as in [what retiring today needs](#assets-needed-to-retire-today).
- **When it's enough**, how much more a month you could spend for good.

Amounts a month come in steps of 10 and the one-time amount in steps of 1,000 (more for a currency with small units), rounded so that they're enough. The search uses the futures of [the earliest Monday](#the-earliest-monday), so a plan with one of the changes can stop on that day. There's no amount when even spending nothing isn't enough, when no work comes before the day, or above a hundred years of spending in all.

### A life in three parts

`PlanLife` is a plan's life by who pays for it, when you stop on a given day: work until that day, your own money from it, and pensions from the birthday the first one is paid. A part that would last no time isn't there. A plan without a pension, or one paid only after its end, has no third part, and one whose pension starts before you stop has no second.

- **A month** (`PlanDocument.lifeMonth(on:stop:start:birthDate:)`) is what the plan spends that month in today's money, by group, with the factor of the later phase of spending in force and the lines with dates that run; and what's paid to you: the pay of the work phase, pensions and other income. `LifeMonth.paidBy` says who pays for it: what's paid to you first, then your money. It takes no taxes on your money, and no returns.
- **What happens** in each part, by date: one-off events (the end of June when the plan names no month, or of December in the year it starts), costs with dates that start or end, work that starts, or ends with none after it, other income, pensions, later phases of spending, and accounts that open at an age, with what they hold on the day the plan starts. What has happened by then isn't there.

## Assets needed to retire today

- **Assets needed today** are the plan assets at the start that would make retiring at today's age succeed in the plan's confidence share of futures, with everything else as planned.
- **Readiness** is today's plan assets divided by that: "58% of what you'd need to retire today". It is at least 100% exactly when retiring today reaches the confidence level, so it never disagrees with the headline.
- **How it's found.** Extra money X is added only to the taxable money you can draw, at the target mix in force in the first year of retiring today, costing what it's worth; locked accounts stay as they are (more of them wouldn't pay for the years before they open). When today's assets are more than enough, X is negative: that much comes out of the money you can draw in proportion, pre-tax groups open today included. **Assets needed = today's plan assets + X.** The search doubles (or halves) the plan assets until the confidence level is crossed, then bisects on a log scale until within 1%; the amount reported is the bracket's upper end. Every amount uses the same random draws.
- **Limits.** At most 20 times today's plan assets ("more than 20 times your plan assets", no readiness). Going down, it stops when the money you can draw is empty or the plan assets are a twentieth of today's: "at most" that amount, with readiness a lower bound (`AssetsNeeded.leavesOnlyLockedMoney`: "at most what's locked away").

## Chapters

`PlanChapters` splits a plan's years into chapters, so a plan can be shown by the stages of a life rather than by the sections of its file. A chapter is a stretch of calendar years in which the same things pay for your life, judged on 31 December of each year:

- **Working.** One chapter per work phase: the phase in force on that day. Years before retirement with no phase in force are a chapter of their own (`betweenWork`), lived on savings.
- **Retired**, from the year work stops: `bridge` until a pension is paid, then `pensions`, with a new chapter each time retirement spending moves to another phase. A phase that starts before retirement applies from it.

So a chapter starts in the year the work phase changes, work stops, the first pension is paid or a spending phase begins in retirement; a change during a year starts the chapter in that year. How long a chapter is says nothing about how much it holds.

- **Items.** Every other input belongs to the chapter it starts or happens in: a later pension, other income (from retirement: the chapter work stops in), a contribution, an event, a change of the target mix. Each chapter lists its items (`items`), then those still in force from earlier chapters (`continuing`). Inputs that apply in none of the plan's years are listed apart (`outside`): an event after the end or in a month that ended by the start, a work phase over before the start, spending while working when you retire today.
- **From the library.** `Planner.chapters(plan:library:retirementAge:)` reads the start and the birth date as a run does. A plan that asks for the earliest age needs the age passed in: a result's, or the one recorded at the last check-in.

## Ages without

The earliest retirement age reaching the confidence level with one thing different from the plan (`PlanAnswer.agesWithout`, an `AgeWithout` each):

- **The coast age** (`PlannerOptions.solveCoastAge`): saving nothing more from the start date. Each work phase pays at most the spending while working, without real growth, and contributions stop; events stay. It answers "if I stopped saving today, when could I still retire?" Check-ins record it (`Headline.coastAge`), and the coast point milestone is the first check-in where it's at or under the age the first pension starts ([PROGRESS.md](PROGRESS.md#milestones)).
- **Without each uncertain windfall** (`PlannerOptions.solveWithoutWindfalls`): an event that brings money, likely but not certain (`Planner.uncertainWindfalls(_:)`), never comes. Its probability becomes 0 rather than the event being removed, so the other events' draws stay the same.
- **The pace age** (`PlannerOptions.solvePaceAge`): saving at your pace of the last 12 months until retirement instead of as the plan says ([Continue as you have](#continue-as-you-have)). It answers "if I keep saving as I have, when can I retire?" There's none without a pace. Check-ins record it (`Headline.paceAge`), and Progress draws it next to the earliest age ([PROGRESS.md](PROGRESS.md#the-answer-over-time-m2)).

Each is a bisection over ages, from the plan's own earliest age (having less never makes an earlier age work; the pace age from today's age, as the pace may save more than the plan) up to the oldest scanned, with the same futures as the plan's run: about seven ages each instead of the whole scan. A plan without an earliest age has none of these either, except the pace age. `Planner.plan(_:without:)` and `Planner.plan(_:atPace:library:)` make the changed plan, so a full run of it finds the same age (`AgesWithoutTests`). The run reports them as one phase (`PlannerProgress.Phase.agesWithout`).

## Continue as you have

How much you've actually been saving, for a plan that goes on at that pace. The pace comes from the tracker (`SavingPace`, in Tracker: `Valuator.savingPace(asOf:inflation:)`); `retire plan pace` prints it month by month.

- **Saved.** What each plan asset saved at each check-in ([PROGRESS.md](PROGRESS.md#saved)), so a new account's first deposit or opening counts only as far as money moved from a tracked account paid for it, spread evenly over the days since that account's record before, so an account valued each quarter saves over the quarter, not in its last month. An account paid regularly, at least three times, with check-ins in between that record nothing (a pension fund marked unchanged between its quarterly statements), is spread from the last time it was paid, and its first payment over as long as the time to its second, but never over more than half as long again as its usual time between payments. Only a payment like its usual one (above zero and at most twice the median payment) is spread back, so a one-off, in or out, stays at its check-in. A trades account's deposits stay at the check-in they were made before, and so does what an account closed since the check-in before held. An account goes on saving at the rate of its latest payment to the latest check-in when it's paid regularly and isn't valued since, or is paid less often than plan assets are valued (a pension fund paid each quarter, marked unchanged in between), or when it's valued less often than plan assets and not since (one valued once a year); "less often" is over half as long again as the usual time between check-ins. An account valued since its latest payment goes on only while its next payment isn't overdue (no more than half as long again as its usual time between payments), as one that stopped paying in has stopped saving. It goes on for at most as long again, also from a payment before the months, up to 23 months before the latest check-in (money taken out and one-offs among regular payments aren't carried forward, but a single payment into an account skipped at the check-ins before and after it is, as it can't be told apart from a yearly statement); `retire plan pace` lists it as carried forward. Money moved between two plan assets cancels out: at each check-in, what went in and came out, up to the smaller of the two, comes off each side pro rata before the rest is spread. Any money in and out at the same check-in counts as moved, even between accounts that didn't pay each other, when the smaller is at least half the larger.
- **Months.** The days are grouped into months ending on the same day of the month as the latest check-in (on each month's last day when it's a month end), the last 12 of them, or each whole month since every plan asset is tracked when there are fewer: since the latest first record of a plan asset opened before the first check-in, as the months before it would count as saving nothing for that account. An account opened later is new, and its months before it count as nothing. In today's money, with the library's inflation index, when the index covers every month; otherwise each check-in's amount stays in its own money.
- **Unusual months.** When you usually save (the usual month, the median, is above zero), a month that saves at least twice the usual and at least 1% of plan assets counts as the usual month, as Progress marks a check-in where you saved more than usual; so does a month that takes out at least 1% of plan assets. An inheritance or a car stays out of the pace, as the plan keeps one-offs in its `events`. When you usually save nothing, no month is unusual, so a one-off stays in the pace.
- **The pace** is the months' total with those, scaled to a year with fewer than 12 months, and none with fewer than 3. With 13 months or more, the lowest and highest pace of the 12 months ending at each of the last month ends, up to 12, give its range over the past year (each with its unusual months by plan assets at its end), when the inflation index covers those months too. The months before the last 12 aren't checked for missing values or left-out accounts.
- **The plan at the pace** (`Planner.plan(_:atPace:library:)`) is the plan with its saving replaced by the pace, from the plan's start date, held flat in today's money until retirement. Its work phases are replaced, from the start to retirement, by phases paying the spending while working plus the pace, without real growth: each working year then saves the pace, and a pace below zero sells from the money you can draw. Other income and pensions at a fixed age reach your accounts, so the pace already holds them for the months they were paid in (counted by each month's last day), and the income is that much less; one that starts later adds to the saving, and one that stops lowers it. A phase whose income would fall below zero (a pace that takes out more than the spending while working) leaves it at none and raises that spending by the shortfall, so every working year still saves the pace. What went into an account that opens at a later age (`availableFromAge`) or is pre-tax (`withdrawalTaxRate`), each unusual month counted as the usual one, split as that month was or, for a month that took money out, as the usual months were (as that month was, when the usual months saved nothing or less) (`SavingPace.byAccountInPace`), is a yearly contribution into it, and the rest is saved where the plan saves cash; what went into accounts the plan excludes (`portfolio.exclude`) isn't saved. The plan's yearly contributions give way to the pace; one-off contributions and events stay, as the pace leaves out unusual months. Spending, pensions, returns, taxes and everything else stay the plan's. Its earliest age is the pace age ([Ages without](#ages-without)).

## Milestones

`MilestoneLadder` lists a plan's milestones ([PROGRESS.md](PROGRESS.md#milestones)), each an amount of plan assets: round amounts (1, 1.5, 2, 2.5, 3, 4, 5, 6 and 7.5 times a power of ten, from `roundFloor`, 10,000), years of the plan's retirement spending, shares of what retiring today needs (`neededToday`), and the crossover (`crossover(plan:library:valuator:on:)`: the saving of the work phase in force over the median growth of the plan's mix, from `Planner.growth(of:assumptions:)`). `reached(values:readiness:coastAges:crossovers:)` finds those reached, each at the first value of plan assets above every one before it (the shares from the recorded readiness; the crossover at the first value at or above the crossover of its day, after a first day with one below it), and `reached(plan:library:valuator:through:)` reads the values from the line Progress draws: each check-in and the end of each month without one, from the first record of a plan asset (`DateGrid.checkInsAndMonthEnds`), with each day's crossover as it stood then (`crossover(plan:library:valuator:asItStoodOn:)`: that day's saving, and without a target mix the money you could draw that day), so a crossover reached keeps its date; `ahead(of:readiness:median:)` dates the rest where the median future first reaches them, by days between its year-ends; `next(after:readiness:)` is the lowest ahead, with how far there. With a readiness, what retiring today needs is worked out from it, so the shares agree with it.

## Calculations

`Planner.calculations(plan:library:options:)` runs a plan in full and writes, as Markdown, every input and result behind its answer: the plan as read (taxes, spending, work, pensions, other income, contributions, events, the target mix, each class's mean, median, volatility and income yield, with a line for a class whose mean is 5 points or more above its median, since a mix collects part of that), the starting portfolio by group with what was paid and a pre-tax group's tax on withdrawals, the chance of success by retirement age, the deterministic run and the median run year by year (income, windfalls, spending, expenses, each tax: on investments, on wealth and on withdrawals, what was sold, what was saved into accounts, contributions included, and the value at the end, so income, windfalls and what was sold, less spending, expenses and taxes, is what was saved; the year a run fails shows the spending it set out to pay with what it still sold and the taxes on it, and the line under the table says how far the year is short and what's left in accounts that can't be drawn yet), flexible spending's summary, why runs fail and the warnings. Anonymized (`CalculationsOptions.anonymize`), names become generic ("Work 1", "Accounts available later 1", "Pre-tax accounts 1"), dates become years and amounts are rounded (to 100, or `rounding`), so the file can be given to someone else. The app's *Export Calculations…* and `retire plan debug` write it. `retire plan debug --json` prints the deterministic run alone instead (`Planner.deterministicRun(plan:library:retirementAge:today:)`): the groups of accounts it starts from and every year, unrounded, at the plan's retirement age (today's, when the plan asks for the earliest) or at `--age`. It runs no simulation, so it's quick, and [the oracle](../tools/oracle/README.md) works its years out again.

## Engine details

`Planner.run(plan:library:options:progress:)` is the entry point; `PlanResult` holds what the Plan screen shows; `Planner.validate(plan:library:options:)` lists a plan's problems without running it.

- **Ages** start on the birthday: an account available from an age opens on it, a pension starts on it, a spending phase's factor applies from it (the year it starts in spends at the factor before for the days before it), and other income starts on it, or the day work stops, and stops the day before the birthday at its `untilAge`. A year's age, in the tables and for the target mix, is the age reached during it.
- **Random numbers.** xoshiro256** seeded through SplitMix64, with one stream per run and calendar year for markets and one per run and event for the uncertain events. Run *r* always gets the same draws, so every retirement age, what-if and fast run shares them, and years and events keep their draws when a later check-in starts the plan after a New Year.
- **Speed.** Everything that doesn't depend on markets (income, spending, contributions, the target mix in force) is laid out once per retirement age (`AgeSchedule`), and every run at that age reads it. A what-if runs a quick estimate with fewer runs first (`PlannerOptions.fast`), then the full run, with the same draws.
- **Threads.** A run computes on the planner's own threads (`PlannerExecutor`, one per core), never on Swift's cooperative thread pool. Loops over runs check for cancellation every 64 runs.
- **Progress.** An optional handler is told where the run is (`PlannerProgress`: the phase, what's done of it and the whole run's share; `phaseText(number:)` says it in words, "Simulating 1,234 / 2,000 runs", for the app's progress card and the CLI's progress line), at most about ten times a second, the last update always. Counting never changes the results.
- **Results.** The fan, the failures and the paths are for the focus age: the plan's age, else the earliest age, else the oldest scanned. The median path is the run in the middle when runs are ranked by the year they fail, then by what's left at the end. `PlanResult.headline(date:)` and `baseline(created:kind:label:)` make the files described in [PROGRESS.md](PROGRESS.md). `planHash` is FNV-1a (64-bit) of the plan's canonical JSON.

## Testing the engine

- **Checked by hand** (`DeterministicTests`): with zero volatility and known returns, paths match closed forms: drawdown, saving, income from work growing in real terms, the gain share of sales, inflation counting as gain, a sale with no recorded cost taxed on its whole value, investment income taxed the following year, the wealth tax above its allowance and only on the money you can draw, a part year, accounts opening on the birthday at their age (the days before it paid from the money open until then, and the wealth tax for the part after it), a spending phase starting on the birthday, bridge failures and when locked money is too small to bridge, pensions, other income (from an age and from retirement, until an age), events and contributions, and a year selling taxable and pre-tax money together. Pre-tax accounts (`PreTaxTests`): a rate taken from what's sold, a rate of 0 untaxed on gains and income, a locked pre-tax account keeping its rate once open, groups with different rates kept apart, bridging counted after the rate, open pre-tax money wealth-taxed, debts paid from open pre-tax money after its tax (counted in the first year's taxes but not paid from its income, counted once in a part year's taxes, and taken off the plan assets but not a baseline's start) and the part it can't cover left out of the plan assets, the tax among the taxes per year, and a pre-tax account at 0% with no investment tax planning like the same account without a rate.
- **Rebalancing** (`RebalancingTests`): yearly rebalancing to the target or the starting mix, holding cash doesn't lower the tax on sales, locked accounts keep their own mix, open pre-tax accounts go to the target mix.
- **A mix's growth** (`MixGrowthTests`): the deterministic run grows a mix of equity and crypto at the mix's median worked out by hand, a part of a year by its part, one class alone at its own median, and ends within a fifth of the Monte Carlo runs' median after 25 years.
- **Invariants** (`InvariantTests`): Monte Carlo with zero volatility equals the deterministic run; more savings and working longer never lower the chance of success; more spending never gives an earlier age, and a higher tax on investments never a higher chance, with and without flexible spending; readiness reaches 100% exactly when retiring today reaches the confidence level, on made-up plans and the example library's; the same seed gives the same results; fast runs are the first runs of the full set; percentiles are ordered.
- **The years add up** (`YearRowTests`): every year of the deterministic and the median path, on the example library's plans and on plans with pre-tax accounts, locked money, contributions, events, flexible spending and debts: income, windfalls and what was sold, less spending, expenses and the taxes the year paid (not the tax on paying off debts at the start), is what went into accounts; and the plan assets at the start of the year grow by half the year's returns, take what went in and give what was sold, and grow by the other half to its end, worked out apart from the engine: with every class at one median, the deterministic run grows by it; with equity alone, the median path is one run's draws, the median run's. The calculations report's year tables add up the same way (`CalculationsTests`).
- **Withdrawal rates** (`WithdrawalRateTests`): the table in [Safe withdrawal rates implied by the defaults](#safe-withdrawal-rates-implied-by-the-defaults) from the engine's sustainable spending, retiring today with no tax: without volatility the closed form, for a whole first year and a part one; the 30-year column at 2,000 runs to ±0.25 percentage points; and, in release builds or with `PLANNER_REFERENCE_TESTS=1`, the whole table at 30,000 runs to ±0.1.
- **The searches** (`SolverTests`, `AssetsNeededTests`, `AssetsNeededAccessTests`): the earliest age and the sustainable spending on plans worked out by hand; the assets needed against a closed form, reaching the confidence while 2% less doesn't, the extra going only into the taxable money you can draw, money taken out of open pre-tax groups too (all of it in an open Roth IRA isn't locked away), and the search's limits.
- **Chapters** (`ChapterTests`): the example library's plans by hand, a second pension, other income, a gap between work phases, spending phases before retirement, retiring at an age already passed, and inputs outside the plan's years.
- **The earliest Monday** (`EarliestMondayTests`): stopping on a birthday is the plan at that age, the Monday found reaches the level and the one before misses it, it's near the earliest age, stopping work by the day worked out by hand, no Monday when you can stop now or never can, and the runs that weren't simulated say the same as simulating them, on plans that settle them and plans that don't, and nothing else in the answer changes.
- **Comparing plans** (`StopDayTests`): the day is the one a full run finds from wherever the search starts, today and never, a group's time worked out by hand, a group with a line that ends, and every group of the example library.
- **Trying a change** (`PlanTrialTests`): the effect of a change and of none, today and never, and a trial moved onto another change: other values, the same value, lines and their totals, lists with items added and taken away, and something gone.
- **Ideas** (`PlanIdeaTests`): what each idea changes, that taking them out in any order leaves the plan as it was, where they're offered, and that each moves the example library's day the right way.
- **Something ahead** (`SomethingAheadTests`): an event, a line on top, an income, taking each out again, and the years to pick from.
- **Picking a day** (`WaysToStopTests`): the amounts worked out by hand, each enough and one step less not, with flexible spending too, and the days without some of them.
- **A life in three parts** (`PlanLifeTests`): the parts and their years, those left out, each kind of event on its day, and months worked out by hand, while working and after.
- **Ages without** (`AgesWithoutTests`): saving nothing more caps pay and stops contributions, the plan at the pace saves the pace, the coast age, the age without a windfall and the pace age (later and earlier than the plan's) each match a full scan of the changed plan, nothing without an earliest age or a pace, and the bisection's steps.
- **Saving pace** (`SavingPaceTests`, in TrackerTests): an unusual month above and below, fewer months scaled to a year, what a check-in saved spread over its days, a payment every quarter, a one-off in or out among regular payments, an account carried forward from its yearly value, money moved between plan assets, today's money, the range, and an account without what was saved into it.
- **Milestones** (`MilestoneTests`): the round amounts, none below 10,000 while the other kinds have no floor, every kind on one ladder, a milestone reached once (not below the first value, not again after a fall), at a month end without a check-in too, the shares from recorded readiness, the example library's check-ins, dates between year-ends worked out by hand, the next one and how far there, and the crossover. Only forward: replaying the example library and one whose plan assets fall back check-in by check-in, a milestone once reached stays reached on the same day, a crossover too when the mix moves it later, each day judged by its own saving and mix; and the dates ahead rise with the amounts.
- **The example library's answer** (RetireCLITests' `AuditGoldenTests`): the earliest age, the success curve, the chance at the target age, the readiness, what retiring today needs, the sustainable spending and the ages without, from a run of 50 with the plan's seed, to 4 significant figures, in the golden file of `retire audit --json --plan base`, so a change to the engine shows as a diff.
- **Flexible spending** (`FlexibleSpendingTests`), **target mix** (`TargetMixTests`), **returns** (`ReturnModelTests`), **validation** (`ValidationTests`), **progress** (`ProgressTests`), **calculations** (`CalculationsTests`) and **the example library** (`ExampleLibraryTests`).
- **A second implementation** (`tools/oracle/planner.py`, `make oracle`): the deterministic run worked out again in Python from this document, year by year, for the example library's plans and changed copies of them at several retirement ages ([its README](../tools/oracle/README.md)).
- **Fast.** A performance test runs the full scan (2,000 runs × 58 years × 38 ages) in release builds, or with `PLANNER_PERF_TESTS=1`: `swift test -c release -Xswiftc -enable-testing --filter PlannerTests.PerformanceTests`.
