# RevNote

A native iOS app (SwiftUI + SwiftData, iOS 17+) for logging vehicle service, fuel, spending and receipts, with reminders and printable reports. Every feature is free: there is no paywall or in-app purchase.

See [RESEARCH.md](RESEARCH.md) for the feature research and the name check, and [DESIGN-NOTES.md](DESIGN-NOTES.md) for notes on the reference app's visual design.

## Look and feel

- **Logo and wordmark.** The app icon is the "needle check" logo (a gauge whose needle is a checkmark). In the app and on every PDF the logo is the **Rev**Note wordmark with that gauge drawn as the "o" in Note, centered at the top of the Dashboard and Settings (no separate icon). One renderer (`RevNoteLogo` in `Views/Brand.swift`) draws it for both, so they always match.
- **Title Case** for every screen title, section header, button and category name (e.g. "Log Expense", "Oil Change", "Car Wash").
- **Home Screen shortcuts:** touch and hold the RevNote icon for **Add Service**, **Add Fuel**, **Log Car Wash** and **Scan Receipt** (iOS allows four). Scan Receipt asks what the receipt is for (service, fuel, registration & taxes, car wash, detailing, cleaning supplies, accessories, other), then opens the document scanner (or camera, or photo library) and reads the amount, date and shop. If Face ID lock is on, the shortcut's screen opens after you unlock.
- **Tabs:** Dashboard, Garage, Service, Docs and Reports. The full entry history is under Reports → History.

- **Dark theme by default.** You can switch to Light or follow the system setting in Settings → Appearance.
- **Five color schemes** in Settings → Color scheme: Graphite & Ice (default), Electric, Sport, Heritage and Emerald. Each uses one accent color, like a modern car display. Amber and red are kept for warnings. The research and a side-by-side image are in [DESIGN-NOTES.md](DESIGN-NOTES.md#color-schemes-research-2026-12-11).
- **Dashboard styled like a car's instrument cluster:**
  - a "spend this month" gauge (with the 12-month average) and a fuel-economy gauge (or cost per mile);
  - the vehicle photo with a digital odometer and the distance driven this year;
  - warning lights (oil, tires, brakes, battery, inspection, other service, documents): green when everything is good, yellow when due within 30 days or near the mileage, red when overdue or expired, and dim gray when nothing is scheduled for it. DOCS includes insurance, other documents and the registration date;
  - under the lights, only the yellow and red items are listed (red first), including warranties ending soon. When everything is green it says "All Good" with the next item coming up. The next booked appointment shows on an "APPT" line above.
  The cluster stays dark even in the light theme.
- **Vehicle screen:** large photo header, odometer card, fuel economy and cost-per-mile tiles, a spending split, life-left bars on each maintenance item, and a colored timeline of services, fill-ups and expenses.
- **Service detail:** a life-left gauge (% left, miles and months to go) and a paper-receipt cost breakdown listing each part.
- **Adding a service** starts with a searchable grid of colored service-type tiles, plus a **Car Care** row with **Car Wash** and **Detailing**. Those two are saved as expenses (each its own category), so they count toward spending but stay out of the maintenance report.
- **Where the work was done:** each service has Company, Shop or location name, and Address. The service detail shows them with a tap-for-directions address, and the PDF service log lists them. "Done: Log This Service" on an appointment carries over its shop, address, category and title.
- **Fuel logging:** enter any two of Gallons, Price per gal and Total Cost; the third is filled in and marked "Calculated". If you type over a calculated value, the total is recalculated instead and pump gallons are never changed. Last time's price is shown as a hint, not pre-filled. Pick the **Octane** (85, 87 Regular, 88/E15, 89, 90, 91, 92, 93, 94, E85) or diesel grade (#2, #1, B20); it defaults to the last fill-up's grade and shows as a chip in the history. Fill-ups without an odometer reading count toward spending but not MPG.
- **Docs tab papers:** the Documents section has an **Add Document** button (also in the + menu) for Registration, Title, Inspection, Warranty, Receipt, Manual or Other. Each takes photos, scans or PDFs from Files and an optional expiration date. A registration card's expiration date becomes the vehicle's registration date on the dashboard, its reminder and PDFs.
- **Vehicle names:** tap the name on a vehicle's screen to add or change a nickname; without one it shows as "Year Make Model Trim".
- **Plate, VIN and registration** show in a strip on the dashboard cluster. Set the registration expiry in the vehicle's Identification section; it turns amber 30 days out and red when expired, you get a reminder a month before, and it appears on PDF reports. Log the renewal as a **Registration & Taxes** expense (there's a Registration quick-add preset and a Scan Receipt tile).
- Fuel entries show chips for date, odometer, gallons and price, with an up or down arrow against the previous fill-up. Category colors are the same everywhere: icons, bars, charts and reports.

## Features

**Garage**
- Any number of vehicles, each with a photo (pick from the photo library or take one with the camera, change or remove it later), name, make, model, year, trim, VIN, plate, color, fuel type, distance unit (mi or km), currency, purchase date, price and **mileage at purchase**, notes. With a purchase mileage, the vehicle screen shows how far you've driven since you bought it (e.g. "2,230 mi driven since you bought it on Sep 8, 2026").
- Odometer history with a chart. Odometer readings are updated automatically from services and fill-ups.
- Retire a vehicle (kept in history, hidden from the active lists) or delete it.

**Log**
- **Specific service types:** besides oil, tires, brakes and battery, the Add Service grid has Alignment, Brake Fluid, Coolant Flush, Transmission Fluid, Front and Rear Differential Fluid, Transfer Case Fluid, Spark Plugs, Serpentine Belt and U-Joint Greasing, so each resets its own reminder.
- **DIY jobs:** turning on "Did It Myself" switches the shop fields to "Where Parts Were Bought", with a parts-store finder.
- **Mods & Upgrades:** aftermarket upgrades (lift, wheels, lights, winch) get their own card on the vehicle page with a count and total, apart from maintenance.
- **Mileage check-in:** if a vehicle's odometer hasn't been updated in a set number of days (10 by default, at 6 PM), RevNote reminds you to enter it. Change or turn it off in Settings.
- **Where it happened:** fuel, expense and service entries have a place picker backed by Apple Maps. *Nearby* lists gas stations (or EV chargers), car washes, auto parts stores or repair shops around you, closest first with distance; *Search* finds any business or address by name; *Recent* shows places you've used before. Picking one fills in the name and full address and saves its map location. Nearby needs location "While Using the App" and only checks it while the picker is open; Search and Recent work without location. The address appears in the PDF and CSV exports.
- Service records: category (oil, tires, brakes, battery and more), cost, parts cost, vendor, odometer, date, notes and parts used from the inventory.
- Fuel logs: volume, price per unit and total (any two fill in the third), full or partial fill, missed previous fill-up, station. Fuel economy (mpg, L/100 km or mi/kWh) and cost per distance.
- Expenses: insurance, registration & taxes, parking, tolls, car wash & detailing, cleaning supplies, storage, loan or lease payments, fines, accessories and other. Quick-add presets come ready to use (Car wash, Detailing, Cleaning supplies, Accessory, Parking, Tolls); set a price on one in Settings → Expense presets and it fills in automatically, for example your regular car wash.
- Attachments on every entry: camera, photo library, VisionKit document scan or Files. QuickLook preview.
- **Receipt OCR** (Vision): pre-fills the amount, date and vendor from a receipt photo or scan.
- Search, filter by type and vehicle, swipe to delete.

**Service tab: appointments, reminders and factory plans**
- **One vehicle at a time:** tap a vehicle at the top to see only its information, split into Plan (appointments, service plan, reminders), Warranty and Manuals (plus document expirations).
- **Extended warranty:** Service → vehicle → Warranty → Add Extended Warranty. Set years, miles, deductible and contract details, and whether it counts from when the vehicle was new or from when the plan started. It's tracked and alerted like the factory warranties, and included in backups.
- **Appointments:** book a shop or dealer visit with date and time, service type, shop, address, phone and notes. They show on the Dashboard (cluster and Appointments card), the vehicle screen and the Service tab. Notifications go out the evening before (6 PM) and again before you go (choose the lead time, or 7 AM that morning). "Done: log this service" opens a pre-filled service entry.
- **Factory maintenance plans** for the 2025 Jeep Wrangler 4xe and the 2024 Toyota RAV4 Hybrid, taken from the manufacturers' own schedules: a mileage chart (every 10,000 mi for the Jeep, every 5,000 mi for the RAV4), each item's interval, a Severe use switch (off-road, towing, dust, short trips) and "Add plan to my reminders". A vehicle is matched by make, model and year when you add or edit it, and the plan is added to its reminders automatically.
- **Warranty tracking:** every factory warranty (basic, powertrain, hybrid battery, emissions, rust-through) with a bar for time and miles used. Set the in-service date (the day the car was first sold) on the plan screen. RevNote warns 60 days before a warranty's date ends and when you come within 1,000 mi of its mileage limit, and the Dashboard lists warranties ending soon.
- Maintenance schedules by time, by distance, or both, with templates. Progress ring and overdue or due-soon status.
- Local notifications: date reminders 7 days before (items already overdue show as red warning lights instead of a notification on every launch); mileage alerts when the odometer reaches the target. "Mark done" rolls the schedule forward, and logging a matching service resets it.
- "Send a test notification" in Settings shows what a reminder looks like.

**Docs tab**
- **Insurance cards:** insurer, policy number, effective and expiry dates, claims phone, and front and back photos. Shown as a card; tap to show it full screen (for example at a traffic stop), with an Edit button there. **Update Insurance** under the card edits it, adds a renewal, or starts a new company. The replaced card moves to Past Cards and stops triggering alerts. Reminder 14 days before the current one expires.
- **Owner's manual and warranty booklet:** the official PDFs for matched vehicles download with one tap, are saved in the app and work offline. The RAV4 has three manual editions (Japan-built, and Canada-built before and after July 2024); entering the VIN picks the right one. It also has the 2024 Quick Reference Guide.
- Other documents (registration, title, inspection and more) with expiry reminders 14 days before. You can add your own PDF from Files.

**Dashboard**
- Year-to-date spending, cost per distance, average economy and distance driven, filterable by vehicle.
- Swift Charts: monthly spending stacked by type, a donut by category, and a fuel economy trend.
- Due-soon reminders and recent activity.

**Reports**
- **One-tap yearly PDF reports**: pick one vehicle (or all) and a year, then create either:
  - a **Spending report**: totals, spending by category (count, amount, share), spending by month (service, fuel, expenses), and every entry; or
  - a **Service & maintenance report**: a maintenance summary (times done, last date and odometer, cost), upcoming maintenance with due dates and status, and the service log with parts used and DIY jobs.
- Custom reports: filter by one or more vehicles, a date range (presets or custom) and entry types.
- Summary, monthly chart, spending by category, and a vehicle comparison table.
- **PDF export** in RevNote's look: a dark header band with the logo, the RevNote wordmark and your color scheme's accent, accent-colored section titles and table headers, and a branded footer with page numbers. US Letter, with a vehicle header and photo, summary, paginated table and optional receipt thumbnails). Preview in-app, share, or **print** through the system print sheet.
- **CSV export** for spreadsheets.
- A per-vehicle service-history PDF (e.g. for selling the car), with an option to hide prices.

**More**
- Parts and supplies inventory with stock levels. Using a part in a service deducts it.
- Nearby repair shops (MapKit search), opened in Maps.
- On-device AI assistant and spec-sheet fill-in (Apple Intelligence via the Foundation Models framework, iOS 26+ on supported devices; hidden elsewhere).
- iCloud sync (CloudKit-backed SwiftData), with a status display in Settings.
- Backup to a single `.json` file (including attachments) and restore by merging or replacing.
- Face ID / Touch ID / passcode lock.
- Sample data loader and "delete all data".

## Project layout

```
RevNote.xcodeproj         Xcode project (the RevNote/ folder is synced, so new files are picked up)
Config/Info.plist          Background modes (remote notifications for CloudKit)
Config/RevNote.entitlements  iCloud (CloudKit) container, push
RevNote/RevNoteApp.swift App entry, model container, lock, notification delegate
RevNote/Models/           SwiftData models, enums, statistics (fuel economy, summaries)
RevNote/Services/         OCR, PDF/CSV reports and printing, backup, notifications, app lock, sample data
RevNote/Views/            All screens
```

## Build and run

Open `RevNote.xcodeproj` in Xcode and run the **RevNote** scheme on an iOS simulator or device, or from the command line:

```bash
xcodebuild -project RevNote.xcodeproj -scheme RevNote -destination 'platform=iOS Simulator,name=iPhone 18 Pro' build
```

Launch arguments, useful in the scheme editor while developing:

| Argument | Effect |
|---|---|
| `-seedSampleData` | Load two sample vehicles with a year of history if the store is empty |
| `-resetData` | Delete everything at launch |
| `-skipLock` | Don't show the Face ID lock |
| `-inMemory` | Use an in-memory store (nothing saved) |

## What was verified

Built with Xcode 27.2 with no errors or warnings, and run in the iPhone 18 Pro simulator (iOS 27.2) with sample data:
- Adding a vehicle with a VIN.
- Logging a service with a receipt from the photo library. OCR filled in the total, date and vendor.
- The dashboard and its charts.
- Reports: generating the PDF, previewing it, and opening the system print sheet (3 pages, US Letter).
- The reminders list and the notification permission request.
- Adding a vehicle with a photo from the photo library (shown in the Garage).
- The yearly Spending and Service & maintenance PDFs, for one vehicle and for all vehicles.
- The restyle: the instrument-cluster dashboard, the vehicle screen and timeline, the service detail (gauge and receipt), the service-type tiles (choosing Brakes opens the form with Brakes set), Reports colors, and the light theme.

- The logo update: the new Home Screen icon and the wordmark at the top of the Dashboard and Settings.
- Home Screen shortcuts: the touch-and-hold menu shows all four; Log Car Wash opens a car-wash expense with the app running in the background; Scan Receipt opens from a cold start, and choosing Cleaning supplies opens the expense form and then the document scanner by itself.
- With the Jeep and RAV4 added: downloading the Jeep owner's manual in Docs and opening it, the RAV4's three manual editions, the factory plan and warranty screen, the Service tab, adding an insurance card, booking an appointment (shown in the cluster's APPT line and the Appointments card), the test notification, and the branded Spending PDF.

- Bug-fix pass (Dec 11, 2026): reminders no longer re-fire on every launch and stay under iOS's 64-notification limit; deleted items' reminders are cleared when the app goes to the background; re-saving an entry no longer duplicates odometer history; logging an older service doesn't move a reminder backward; setting the in-service date re-aligns factory-plan dates; backups now include appointments, insurance-card details, trim, in-service date, registration expiry and service shop/address (and skip re-downloadable manuals); "Delete All Data" restores the default presets. A backup → restore round trip was run and checked.
- This round, checked in the simulator: the Car Care tiles (Detailing opens a Detailing expense), Log Car Wash with the $12 preset filled in and saved, booking an appointment and seeing it on the dashboard, "Done: Log This Service" pre-filling the service, the nickname editor, plate and registration in the dashboard strip, the new logo on the dashboard and in the Service & Maintenance PDF, and the Where It Was Done fields.

Not tested in the simulator: camera and document scanning (no camera), Face ID, iCloud sync (simulator builds aren't signed with the entitlements), the AI assistant (needs Apple Intelligence hardware), and printing to a real printer.

## Next steps (you need to configure these)

1. **Signing team.** In Xcode, select the RevNote target, open *Signing & Capabilities* and choose your team (`DEVELOPMENT_TEAM` is empty).
2. **Bundle ID.** Change `com.example.revnote` to an ID you own, e.g. `com.yourcompany.revnote`.
3. **iCloud container.** Create a container in *Signing & Capabilities → iCloud* (e.g. `iCloud.com.yourcompany.revnote`) and replace `iCloud.com.example.revnote` in `Config/RevNote.entitlements`. Keep *CloudKit* and *Push Notifications* on, and *Background Modes → Remote notifications*. Before release, deploy the CloudKit schema to Production in the CloudKit Console.
4. **App Store Connect.** Create the app record, fill in the privacy nutrition labels (data stays on device and in the user's own iCloud; no tracking), add screenshots and a privacy policy URL, then archive and upload with Xcode.
5. **Name.** "RevNote" has no App Store app with that exact name (checked Dec 11, 2026). Nearby names: the note tool at revnote.io (web/Chrome, different category) and the "rednote" social app (one letter off). Consider a subtitle such as "RevNote: Car Service Log" and run a trademark search (e.g. USPTO) on the final name before you submit.
6. **AI features.** These only appear on Apple Intelligence devices running iOS 26 or later; everything else works on iOS 17.
7. **Not in v1:** Home Screen widgets (need a widget extension and an App Group). An Android version and account login are out of scope; iCloud replaces the account. See the feature matrix in RESEARCH.md.

## Known limitations

- The first launch with `-seedSampleData` shows a blank screen briefly while the data loads.
- Mileage reminders fire when the odometer is updated in the app, not in the background.
- Factory plans exist only for the 2025 Jeep Wrangler 4xe and 2024 Toyota RAV4 Hybrid. Other vehicles use the general reminder templates.
- The factory schedules and warranty terms were transcribed from the manufacturers' PDFs on Dec 11, 2026. The vehicle's own manual and dealer are the final word.
- Backup files hold attachments as base64, so they can be large if there are many photos.
