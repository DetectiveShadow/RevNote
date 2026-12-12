# Design notes: the reference app's look

Notes from the reference app's six App Store screenshots (vehicle, oil change, reports, add service, fuel log and timeline), looked at on 2026-12-11. These describe design *patterns* to learn from. RevNote should keep its own colors, icons, artwork and wording and must not copy theirs.

## Overall style

- **Dark-first.** Near-black background (about #111–#161616) with charcoal cards (about #1E1F22) and very thin, lighter borders. It reads as premium and "dashboard-like", close to a car's instrument cluster.
- **One warm accent.** Amber/gold is used for interactive items: edit pencils, "Full Spec Sheet" links, selected tab, chart lines, chips. Other colors appear only as category colors.
- **Color-coded categories.** Each service or cost type has its own hue (teal for fuel, blue for service, purple for mods, pink for documents, orange for oil, red for brakes). The same color appears on the icon, the progress bar and the chart segment.
- **Soft glow and gradients.** Headers have a faint radial glow behind them (warm on the oil change screen, teal on fuel). Cards are flat; depth comes from the glow, not from shadows.
- **Typography.** A rounded, geometric sans. Big numbers are the hero ("$15,712" with the cents smaller and dimmer: ".56"). Small grey labels sit above values ("Odometer", "Cost", "Date"). Units are smaller than the number ("22,820 mi").
- **Floating tab bar.** A pill-shaped, translucent bar floating above the content with 4 icon-only items: home, a center "+", reminders (with a red dot) and the garage. The selected item gets an amber pill behind it.

## Screen by screen

**Vehicle detail ("Know your car")**
- A full-bleed hero photo of the car at the top, running under the status bar, with a back button on top of it.
- An odometer card: big number, a small "last updated from fuel log · date" line and an edit pencil.
- Two half-width tiles: average MPG with its trend arrow, and a fuel/range bar.
- A "Vehicle details" card in a 2×2 grid (make, model, year, engine type), each with a tiny icon, and a link to the full spec sheet.
- A 2-column grid of count tiles (Service: 8 entries, Fuel: 26 entries), with a red badge for overdue items.

**Service detail ("Oil change")**
- A large **circular gauge** (an open arc, like a tachometer) showing "life left" as a percentage, with miles remaining on one side and months remaining on the other, each in its own color.
- Cost and date tiles side by side, then a "Performed by" row.
- **The cost breakdown looks like a paper receipt**: a light card with a perforated/zig-zag edge, line items with quantity × unit price, a dashed divider and a bold total. This is the stand-out detail.

**Reports ("Total clarity")**
- Filter chips at the top: vehicles (with colored dots) and year.
- A hero card with the year total, a "↗ 42% vs last year" badge and a smooth **area chart** by month.
- A thin **segmented bar** showing each category's share of the total.
- A 2×2 grid of category cards: color dot, name, percentage, amount, a tiny sparkline or mini bar chart, and a count ("86 fill-ups · 22.5 MPG").
- A row of three small stat tiles (cost per mile, average fill-up, distance), then a "DIY vs shop" comparison.

**Add service ("Log everything in seconds")**
- A search field and a **2-column grid of large tiles**, one per service type, each with a colorful icon and a label. Tapping a tile starts the form already set to that type, so logging takes one tap fewer than a picker.

**Fuel log ("Every fill-up")**
- A hero card with average MPG, a smooth line chart, a metric switcher (efficiency / cost) and a range picker (6M).
- Three stats under the chart: total cost, miles logged, cost per mile.
- Each fill-up is a compact card: date, small **pill chips** for odometer, gallons and octane, then price per gallon with a red or green arrow (up or down from last time), and the total in an amber pill.

**Timeline ("All maintenance in one timeline")**
- A summary card: services spent, odometer, this year's total, entry count.
- Segmented filter: All / Services / Mods.
- A **vertical timeline** with a colored line on the left and date + odometer headers. Each service card has its icon, name, cost and a **progress bar showing how much life is left** until it's due again ("14,290 mi left · ~May 2028").

## Ideas worth bringing to RevNote (in our own style)

1. A hero vehicle photo at the top of the vehicle screen.
2. Life-left progress on each service in the history, tied to its reminder schedule.
3. The receipt-style cost breakdown card for a service with parts.
4. A grid of service-type tiles when adding a service.
5. Big-number typography with smaller cents and units.
6. Category colors used the same way on icons, bars and charts.
7. Year-over-year change badges on the reports totals.
8. Chip-style details and up/down price arrows on fuel entries.
9. An optional dark theme with RevNote's own accent color (not amber/gold).

**Status (2026-12-11):** all nine are now in RevNote, in its own style: an emerald-green accent, its own category colors and SF Symbols, and no text or artwork from the reference app. RevNote also adds something the reference app doesn't have: a dashboard styled like a modern car's instrument cluster, with two gauges, an odometer readout, warning lights and a "next service" line.

## Color schemes (research, 2026-12-11)

![RevNote's five color schemes on the dashboard](design/color-schemes.png)

### What modern car displays do

- **Neutral base, one accent.** Android Automotive's design system builds its dark theme on grays, keeps any other colors muted, and uses one saturated accent that it raises in saturation so it stands out on dark surfaces. Depth comes from slightly lighter grays, not shadows.
- **"Dark cockpit".** Designers cut visual noise so attention goes to what matters, and keep color under tight control so important information stands out and the rest recedes.
- **Restraint reads as premium.** Reviewers praise Porsche's Taycan cluster for being clean and high-contrast, and criticize clusters with "20 shades of coloring".
- **Themes linked to drive mode.** Lexus turns its display a calm blue in Eco/Normal and red in Sport. Kia offers cluster themes that can follow the drive mode.
- **Warning-light colors have fixed meanings.** Amber means caution and red means danger. An amber gauge can be mistaken for a warning.

### What was wrong with RevNote's cluster

It used green (spend), amber (fuel economy) and red/amber (warning lights) at the same time. The amber economy gauge looked like a caution light, and nothing in the cluster stood out as the most important.

### The fix

- Each scheme has **one accent** (the spend gauge, buttons, charts and selection) plus a **quieter second-gauge color** from the same family or a neutral.
- **Amber and red are kept for warnings** in every scheme.
- The surfaces are near-black with slightly lighter cards.
- You can switch schemes in **Settings → Color scheme**, and the change applies immediately.

| Scheme | Base | Accent | 2nd gauge | Feel |
|---|---|---|---|---|
| **Graphite & Ice** (default) | `#0B0D10` / cards `#15181D` | ice blue `#5AB8FF` | pale blue `#B8DDFF` | Calm, premium, eco/comfort mode. Closest to the research. |
| Electric | navy `#060A13` / `#0E1525` | cyan `#22D3EE` | violet `#8E7CFF` | Modern EV |
| Sport | carbon `#0A0A0B` / `#161617` | crimson `#FF3B5C` | white `#EDEDED` | Sport mode. Note: the accent is close to the red "overdue" color. |
| Heritage | warm black `#0F0D0B` / `#1B1815` | copper `#E39A5B` | cream `#F1E4C8` | Classic analog gauges |
| Emerald | charcoal `#0B0E10` / `#161A1D` | green `#29CC87` | mint `#A4F0CF` | The original RevNote look |

All of these are RevNote's own. None copies a carmaker's or the reference app's exact colors.

Sources:
- [Android Automotive OS design system: color](https://developers.google.com/cars/design/automotive-os/design-system/color?hl=en)
- [Android Auto design system: color](https://developers.google.cn/cars/design/android-auto/design-system/color?hl=en)
- [ustwo: our approach to HMI design](https://ustwo.com/blog/our-experience-approach-to-hmi-design)
- [Automotive UI color research (CMS Conferences)](https://openaccess-api.cms-conferences.org/articles/download/978-1-958651-17-9_13)
- [The Drive: why Porsche's digital gauges are better](https://www.thedrive.com/news/why-porsches-digital-gauges-are-better-than-everyone-elses)
- [Porsche Taycan interior design](https://newsroom.porsche.com/en/products/taycan/interior-design-18552.html)
- [Lexus Optitron meters](https://lexus.com.bh/isfeatures-optitron-meters)
- [Kia owner's manual: LCD cluster themes](https://ownersmanual.kia.com/full_webhelp/SG2/2025/en_GB/topics/chapter5_11_1.html)
- [CarExpert: digital instrument clusters](https://carexpert.com.au/car-news/digital-instrument-clusters-why-have-them)
- [Aumovio: analog meets digital](https://engineering-solutions.aumovio.com/?p=11108)

## Logo concepts (2026-12-11)

![Four RevNote logo concepts](design/logo-concepts.png)

Source SVGs are in `design/logo/`. All use the Graphite & Ice colors and pure shapes (no fonts), so they can be exported at any size.

| | Concept | Idea | Notes |
|---|---|---|---|
| A | Gauge R | The R's bowl is a gauge with tick marks, and its leg is the needle. | Ownable monogram. The ticks get lost at small sizes. |
| B | Needle check | A gauge whose needle is a checkmark: "your car is taken care of". | The clearest at Home Screen and Settings sizes. Matches the dashboard. |
| C | Logbook gauge | A logbook page with a gauge on it. | Literal ("notes about your car"), but reads as a generic document icon. |
| D | R + rev meter | A bold R next to rising rev bars. | Strong letterform, but the bars look like a phone's signal-strength icon. |

The wordmark is "**Rev**Note" with "Rev" in heavy black and "Note" in regular blue.

**Chosen: B, Needle check** (Dec 11, 2026). Now used for:
- the app icon (`design/logo/revnote-icon-1024.png`);
- the `LogoMark` (on a dark tile) and `LogoGlyph` (transparent) images in the asset catalog;
- the `RevNoteWordmark` view: the logo tile, then "Rev" in heavy weight and "Note" in regular weight in the accent color. It's at the top of the Dashboard and in Settings;
- PDF reports: a dark header band like the instrument cluster, with the logo tile, the title and the wordmark, a soft accent gradient on the right and an accent stripe under it; accent section bars and table headers; and a footer with the logo, wordmark, date and page number. The accent follows the chosen color scheme. The gradient uses only solid colors, because PDF viewers drew a see-through gradient with a hard edge.
