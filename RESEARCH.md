# Research: reference app and feature matrix

## Reference app

"Car Maintenance Log: MyAutoLog" by Tapronix LLC ([App Store](https://apps.apple.com/us/app/car-maintenance-log-myautolog/id6748665282), [developer site](https://myautolog.tapronix.com/)).
Researched 2026-12-11.

- Free download with a "Pro" subscription: $3.99/month, $24.99/year, or $149.99 lifetime.
- Rated 4.8 from 94 ratings. Category: Finance.
- The listing doesn't say exactly which features Pro unlocks. The privacy policy names the **AI vehicle assistant** and **AI-generated spec sheets** as Pro features. Reviewers suggest more is gated, for example fleet use with several vehicles. So the matrix below marks features as "Free", "Pro" (confirmed) or "Pro?" (likely gated, not confirmed). Our app ships **everything unlocked**.
- Things the reference app does **not** advertise, but our brief asked for: CSV export, printing, Face ID lock, receipt OCR. We add them as extras.

Our app uses original wording, icons and artwork. Nothing is copied from the reference app.

## Feature matrix

| # | Feature (reference app) | Tier | How our app covers it |
|---|---|---|---|
| 1 | Multiple vehicles in one garage (cars, motorcycles, boats, tractors, generators) | Free / Pro? for many | `Vehicle` model with kind (car, truck, motorcycle, boat, RV, equipment, other), photo, VIN, plate, make/model/year, odometer. No limit on count |
| 2 | Decommission (retire) vehicles and keep their history | Free | `isRetired` flag. Retired vehicles move to a "Retired" section and are left out of the dashboard |
| 3 | Per-vehicle distance unit and currency | Free | Each vehicle has a distance unit (mi/km) and a currency code |
| 4 | Service history: date, mileage, cost, parts, notes, DIY vs shop | Free | `ServiceRecord`: category, title, date, odometer, cost, vendor, notes, DIY flag, parts used, attachments |
| 5 | Upcoming and overdue maintenance view | Free | Dashboard "Due soon" card and the Reminders tab, both sorted by urgency |
| 6 | Reminders by time or mileage (oil, registration, inspection, custom) | Free | `MaintenanceSchedule` with a month interval and/or a distance interval. Local notifications by date. A mileage check runs each time the odometer changes, and posts a notification when the mileage is due |
| 7 | Fuel fill-up logging with MPG / L/100km, cost trends | Free | `FuelLog`: volume, price, total, odometer, full/partial. Stats: MPG or L/100 km, cost per mile/km, chart over time |
| 8 | EV charging sessions (kWh) and plug-in hybrids | Free | Fuel type per entry (gasoline, diesel, electric). Electric entries use kWh and show mi/kWh. PHEVs can log both |
| 9 | Auto-adjust for missed or partial fill-ups | Free | Efficiency is worked out between full fill-ups only. A missed-entry flag resets the calculation chain |
| 10 | Expenses: insurance, parking, tolls, washes, storage, loan/lease, custom presets | Free | `Expense` with built-in categories plus user-defined presets (`ExpensePreset`) |
| 11 | Parts inventory: log purchases, track what's left, pull parts into a service so costs fill in | Pro? | `Part` with quantity on hand and unit cost. Adding a part to a service lowers the quantity on hand and adds its cost to the service total |
| 12 | Documents: insurance, registration, warranty, receipts, inspections | Free / Pro? | `VehicleDocument` with type, expiry date (with an expiry reminder) and attachments |
| 13 | Receipt / photo attachments | Free | `Attachment` (image or PDF data, kept in external storage). Sources: camera, photo library, VisionKit document scanner, Files |
| 14 | — (not advertised) Receipt OCR | Extra | Vision text recognition pulls the total, date and vendor out of a receipt to pre-fill the form |
| 15 | Odometer history | Free | `OdometerReading`, logged automatically from every entry and also by hand. Vehicle detail shows the history |
| 16 | Reports: monthly totals, cost by category, cost per mile | Free / Pro? | Reports tab: filter by vehicle and date range. Totals, by category, by month, cost per distance |
| 17 | Vehicle comparison | Pro? | Compare section in Reports: total cost, cost per distance and efficiency side by side for every vehicle |
| 18 | Professional PDF service-history report, choose services/mods, show/hide prices | Pro? | PDF generator with options: include services / fuel / expenses, show or hide prices. Share, save, print |
| 19 | — (not advertised) CSV export | Extra | CSV of every entry in the filtered range |
| 20 | — (not advertised) Printing | Extra | `UIPrintInteractionController` with the generated PDF |
| 21 | Charts and insights | Free | Swift Charts: monthly spending (stacked by type), by category (donut), fuel efficiency trend |
| 22 | Cross-device cloud sync | Free | SwiftData + CloudKit private database (iCloud account, no separate sign-up) |
| 23 | Backup file / iCloud Drive copy | Free | Export everything to a JSON backup file (attachments included) through the share sheet or Files. Restore from a file |
| 24 | AI vehicle assistant (asks about maintenance, noises, symptoms, using the vehicle's history) | **Pro** | "Ask" screen per vehicle, using Apple's on-device Foundation Models (Apple Intelligence, iOS 26+), with the vehicle's history as context. On older devices the screen explains that it's unavailable. No data leaves the device |
| 25 | AI-generated vehicle spec sheet | **Pro** | "Generate specs" on the vehicle screen, using the same on-device model. The specs are saved to the vehicle and can be edited by hand |
| 26 | Extra vehicle info (tire pressure, specs) | Free | Spec fields: tire size, tire pressure, oil type, engine, notes |
| 27 | Find nearby repair shops | Free | MapKit local search for "auto repair" near the user, opening the result in Maps |
| 28 | Home-screen widgets (mileage, what's due) | Free | **Not in v1.** Needs a widget extension and an App Group. Listed in README next steps |
| 29 | Android app / account login | Free | Out of scope (iOS only, iCloud instead of an account) |
| 30 | — (not advertised) Face ID / passcode lock | Extra | Optional app lock with LocalAuthentication. Locks again when the app goes to the background |

## App name

The candidates below were checked with App Store / web searches on 2026-12-11. No app with any of these exact names turned up. Close neighbours are noted.

| Name | Clash check |
|---|---|
| **Mileward** | No app found. Nearest are rewards apps called "Miles" / "MileUp" (different words, different category) |
| Axle Journal | No exact match. "Car Maintenance Tracker - Axel" exists, which is too close |
| WrenchLedger | No exact match. "WrenchTime" exists, which is close |
| Odoledger | No exact match. "OdoLog" / "OdoDash" exist, which is close |
| Glovebox Ledger | No exact match. "Glovebox Reminder" exists, which is close |
| Garagewise | No exact match. Lots of "Garage …" apps, so a generic word |
| Kept Garage | No exact match. Same "Garage" crowding |

**Chosen name: RevNote** (picked by the owner on 2026-12-11, replacing the earlier working name Mileward). App Store check: no app with that exact name. Nearest are "rednote" (a large social app, one letter off) and RevNote, a web/Chrome note-taking tool at revnote.io (different category). A subtitle like "RevNote: Car Service Log" will help separate it in search. Run a USPTO trademark search before you submit.

Earlier recommendation: Mileward, meaning a steward of your miles. It's short, easy to remember, and it's the most distinct name on the list. Whichever name ships, reserve it in App Store Connect early, because a web search isn't a legal clearance.
