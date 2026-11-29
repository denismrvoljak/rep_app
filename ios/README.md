# Rep for iPhone

A native SwiftUI version of Rep: a minimal workout log that lives on your phone.
Written by Claude Code. The Rails app in the repo root is still the hand-written learning project.

## What it does

- **Log workouts.** Each exercise has set lines like `85 kg × 6`, `70 kg 3×8` or `65 s`. When you add an
  exercise, it's pre-filled with what you did last time, and "last time" is shown under each exercise.
- **Repeat a workout.** Use the **+** menu (recent workouts), swipe right on a workout, or tap
  "Repeat this workout". It copies the exercises and weights to today.
- **Stats for each workout.** Volume, sets, reps, PR badges, est. 1RM per set, and a
  "+6% volume vs last Upper Push" comparison.
- **Progress tab.** Workouts per week, a consistency heatmap, week streak, training split by muscle group,
  and best lifts.
- **Exercise history.** A chart of top weight, est. 1RM or volume over time, plus every session.
- **Export.** Markdown (reads like your notes), CSV (Numbers/Excel) or a JSON backup, through the share
  sheet: Files, AirDrop, Notes, mail. A single workout can be shared or copied as Markdown.
- **Import.** Restore a JSON backup, or load your 2026 notes (bundled, 99 workouts).

Your data is stored on the device with SwiftData. There's no account and no server.

## Run it on your iPhone

You need a Mac with **Xcode 16 or newer** and iOS 17+ on the phone.

1. Open `ios/Rep.xcodeproj` in Xcode.
2. Select the **Rep** target → **Signing & Capabilities** → pick your **Team** (a free personal Apple ID
   works: Xcode → Settings → Accounts → add your Apple ID).
   If Xcode says the bundle identifier is taken, change `com.denismrvoljak.rep` to anything unique.
3. Plug in your iPhone (or pick it over Wi-Fi), choose it as the run destination and press **⌘R**.
4. On the phone, the first time: Settings → General → VPN & Device Management → trust your developer
   certificate. Also turn on Developer Mode if iOS asks (Settings → Privacy & Security → Developer Mode).
5. Open the app → **Load my 2026 log** to start with your history (or start empty).

With a free Apple ID the app's signature expires after 7 days. Just run it again from Xcode; your data stays
(as long as you don't delete the app). A paid developer account ($99/year) makes it last a year, or you
can install it through TestFlight.

You can also try it in the simulator (pick any iPhone simulator and ⌘R), and the SwiftUI previews load the
2026 log automatically.

## Project layout

```
ios/
├── Rep.xcodeproj
├── Rep/
│   ├── RepApp.swift            app entry + tab bar
│   ├── Models/                 SwiftData models, stats/PR maths, formatting
│   ├── Data/                   JSON import/export, Markdown/CSV export, repeat-workout logic
│   ├── Views/                  screens
│   └── Resources/SeedWorkouts.json   your 2026 log, structured
└── tools/
    ├── workout_log_2026.txt    the notes exactly as you wrote them
    └── parse_log.py            turns the notes into SeedWorkouts.json
```

The project uses Xcode's folder-synced groups, so any file you add under `Rep/` is included automatically.

### Regenerating the seed data

The notes were free-form, so `parse_log.py` normalises them:

- Exercise names are merged into one catalogue (`bench`, `Bench Press` → **Bench Press**;
  `EZ bar biceps`, `biceps curls EZ bar` → **EZ Bar Curl**).
- Weights are in kg. Machine values in lbs are converted, and the original lbs value is kept in the note.
- `3x8` means 3 sets of 8. Top sets and backoff sets become separate lines.
- Comments in brackets become notes.

A few judgment calls (fixed in `fix()` in the script):

- "1st March Upper" was written after March 29, so it's dated **April 1**.
- The second "june 25" entry is dated **June 28**.
- "21st Sep" followed by a copied "sep 14" line is **Sep 21**.
- "cable pull 120kg" on March 24 is a **Cable Pull-through**.

After editing the notes or the script, run:

```bash
python3 ios/tools/parse_log.py --report
```

Then delete the app's data (More → Delete all data) and load the log again.

## Ideas for later

- Rest timer between sets
- kg/lbs display setting
- Apple Health workout sync
- Home-screen widget with this week's count
