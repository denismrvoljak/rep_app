#!/usr/bin/env python3
"""Turn the free-form workout notes (workout_log_2026.txt) into the JSON seed
file the iOS app bundles (Rep/Resources/SeedWorkouts.json).

    python3 ios/tools/parse_log.py            # writes the seed file
    python3 ios/tools/parse_log.py --report   # also prints what it parsed

The notes are hand-typed, so this is a pile of heuristics plus a small table of
per-day fixes at the bottom. Weights are stored in kg (lbs are converted and the
original value kept in the entry note).
"""
import json
import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
LOG = HERE / "workout_log_2026.txt"
OUT = HERE.parent / "Rep" / "Resources" / "SeedWorkouts.json"
YEAR = 2026

MONTHS = {
    "jan": 1, "feb": 2, "mar": 3, "apr": 4, "may": 5, "jun": 6,
    "jul": 7, "aug": 8, "sep": 9, "oct": 10, "nov": 11, "dec": 12,
}
MONTH_RE = r"(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*"

# ---------------------------------------------------------------------------
# Exercise catalogue: canonical name -> (category, aliases)
# Categories match the app: chest, back, shoulders, arms, legs, core, cardio, mobility
# ---------------------------------------------------------------------------
CATALOG = {
    "Bench Press": ("chest", ["bench", "bench press"]),
    "Dumbbell Bench Press": ("chest", ["dumbell chest press", "dumbell benchpress", "db press", "dmb press",
                                       "dumbell press", "chest dumbell press"]),
    "Incline Dumbbell Press": ("chest", ["light incline db press", "chest dumbell press incline",
                                         "inclined dumbell chest press"]),
    "Chest Press Machine": ("chest", ["chest press machine"]),
    "Pec Fly Machine": ("chest", ["pec fly", "peck fly"]),
    "Cable Fly": ("chest", ["cable flys", "flys", "cable chest squeeze", "cable chest"]),
    "Dumbbell Fly": ("chest", ["db flys"]),
    "Dip": ("chest", ["dip", "dips", "weighted dip"]),
    "Ring Dip": ("chest", ["ring dip"]),
    "Push-up": ("chest", ["push ups"]),
    "Scapula Push-up": ("chest", ["scapula push up", "scapula pushup"]),

    "Pull-up": ("back", ["pull up", "pull ups", "weighted pull-up"]),
    "Chin-up": ("back", ["chin ups", "chinup"]),
    "Ring Pull-up": ("back", ["ring pull ups"]),
    "Assisted Pull-up Machine": ("back", ["pull up cable"]),
    "Barbell Row": ("back", ["barbell row", "barbell rows"]),
    "Seated Cable Row": ("back", ["seated cable row", "seated row", "cable row", "cable rows", "row machine",
                                  "cable pull"]),
    "Chest Supported Row": ("back", ["chest supported row"]),
    "Lat Pulldown": ("back", ["lat pulldown", "lat pulldown machine", "pull down lat", "lat pulldowns on cable",
                              "pulldown cable", "cable pulldown"]),
    "Straight-Arm Pulldown": ("back", ["cable straightbar lat pulldowns", "straightbar cable pulldowns",
                                       "back cable pulldown straightbar", "wrist cable pulldown"]),
    "Face Pull": ("shoulders", ["face pulls", "face pull"]),
    "Deadlift": ("back", ["deadlift"]),
    "Wide Deadlift": ("back", ["wide deadlift"]),
    "Back Extension": ("core", ["back extensions", "back extension"]),
    "Side Back Extension": ("core", ["side back extensions", "side back extension", "side extensions",
                                     "side extension"]),
    "Dead Hang": ("back", ["hanging on bar"]),

    "Shoulder Press": ("shoulders", ["shoulder press", "dumbell shoulder press", "shoulder dumbell press",
                                     "dmb shoulder press", "shoulder db press"]),
    "Lateral Raise": ("shoulders", ["lateral cable raise", "lateral raise cable", "shoulder flys",
                                    "shoulder fly cable", "cable shoulder fly", "delt cable fly",
                                    "shoulder cable fly"]),
    "Rear Delt Fly": ("shoulders", ["rear delt machine", "rear delt fly"]),
    "Katana Pull": ("shoulders", ["katana pull"]),
    "Plate Halo": ("shoulders", ["plate halos", "halos"]),
    "Front Raise": ("shoulders", ["front raise"]),
    "Upright Row": ("shoulders", ["upright raise"]),
    "Shoulder Rehab": ("mobility", ["shoulder recovery exercise"]),
    "Turkish Get-up": ("core", ["turkish getup"]),
    "Handstand": ("mobility", ["handstands", "handstand hold"]),
    "Pike Pulse": ("shoulders", ["pike pulse"]),

    "EZ Bar Curl": ("arms", ["ez bar biceps", "biceps curls ez bar", "ez bar", "bicep ez curl"]),
    "Supported Curl": ("arms", ["supported biceps curl", "supported biceps barbell curl",
                                "supported biceps dumbell curl", "biceps supported barbell curl",
                                "bicep supported dumbbell", "supported bicep curls", "supported bicep curl",
                                "ez supported biceps", "bicep curl supported", "supported single bicep curl",
                                "bicep single arm support curl"]),
    "Dumbbell Curl": ("arms", ["bicep curls", "bicep curl", "biceps curls incline bench"]),
    "Barbell Curl": ("arms", ["biceps barbell curl"]),
    "Cable Curl": ("arms", ["bicep cable straight bar", "bicep curl on cable", "cable bicep curl",
                            "bicep cable curl", "cable single bicep curl"]),
    "Behind-the-Back Cable Curl": ("arms", ["bicep cable behind back", "biceps cable behind back",
                                            "bicep cable behind the back", "behind the back bicep curl cable"]),
    "Incline Rope Curl": ("arms", ["incline rope curl"]),
    "Hammer Curl": ("arms", ["hammer curls"]),
    "Preacher Curl": ("arms", ["preacher curl"]),
    "Wrist Curl": ("arms", ["wrist curl"]),
    "Triceps Pushdown": ("arms", ["triceps cable", "tricep cable", "triceps pulldown cable",
                                  "triceps cable pulldown", "tricep pulldown", "cable tricep pushdown",
                                  "tricep", "tricep cable row", "cable tricep iso"]),
    "Single-Arm Triceps Pushdown": ("arms", ["single arm tricep cable", "single arm tricep pulldown"]),
    "Cross Triceps Extension": ("arms", ["cross tricep"]),
    "Skull Crusher": ("arms", ["triceps skull", "skull crushers"]),
    "Pullover Skull Crusher": ("arms", ["pull over skull crush"]),

    "Squat": ("legs", ["squat", "barbell squat"]),
    "Front Squat": ("legs", ["front squat"]),
    "Hex Bar Squat": ("legs", ["hex squat"]),
    "Reverse Squat": ("legs", ["reverse squat", "reverse squats"]),
    "Shrimp Squat": ("legs", ["shrimp squat"]),
    "Romanian Deadlift": ("legs", ["barbell rdl", "romanian deadlift", "rdl", "barbell rdls"]),
    "Dumbbell RDL": ("legs", ["db rdl", "dmb rdl", "dumbell rdls", "rdls"]),
    "Good Morning": ("legs", ["seated good morning", "seated goodmorning", "dumbell good morning",
                              "weighted goodmorning"]),
    "Hip Thrust": ("legs", ["hip thrust"]),
    "Glute Bridge (Single Leg)": ("legs", ["glute bridge one leg", "glute bridges one leg",
                                           "single leg glute bridge"]),
    "Cable Hip Extension": ("legs", ["leg cable hip pull", "leg-cable hip pull", "hip pull"]),
    "Lunge": ("legs", ["lunges", "sand bag lunges", "sand-bag lunges", "split squat walk", "lunges barbell"]),
    "Reverse Deficit Lunge": ("legs", ["reverse deficit lunge"]),
    "Split Squat": ("legs", ["split squat"]),
    "Bulgarian Split Squat": ("legs", ["bulgarian split squat", "bulgarian split squat dumbells",
                                       "bulgarian split squat (db)"]),
    "Step-up": ("legs", ["step ups on", "step ups on box", "box step ups",
                         "single leg box step up", "poliqion stepup"]),
    "Calf Raise": ("legs", ["calf press", "calf raises", "calf press machine"]),
    "Leg Extension": ("legs", ["leg extensions", "single leg extension"]),
    "Leg Curl": ("legs", ["hamstring curls", "leg curl", "leg curl seates", "seated single leg curl",
                          "single leg curl", "cattlebell hamstring"]),
    "Hip Abduction": ("legs", ["abduction"]),
    "Hip Adduction": ("legs", ["adduction"]),
    "Kettlebell Swing": ("legs", ["kettlebell swing", "kettlebell swings", "kettle bell swings"]),
    "Box Jump": ("cardio", ["box jump", "jumps"]),
    "Cable Pull-through": ("legs", []),

    "Hanging Leg Raise": ("core", ["hanging leg raise", "hanging leg raises", "hang leg raises", "leg raises",
                                   "hanging knees to chest"]),
    "Plank": ("core", ["plank"]),
    "Side Plank": ("core", ["side plank"]),
    "Copenhagen Plank": ("core", ["cph plank", "one leg plank"]),
    "Weighted Crunch": ("core", ["abs crunches", "plate crunches", "crunches", "weighted crunch (plate)",
                                 "weighted crunch"]),
    "Plate Rotation": ("core", ["plate rotations"]),
    "Knee Tuck Jump": ("cardio", ["knee tucks"]),
    "Abs": ("core", ["abs"]),

    "Run": ("cardio", ["run"]),
    "Bike": ("cardio", ["bike", "assault bike"]),
    "Stairmaster": ("cardio", ["stairmaster"]),
    "Sprints": ("cardio", ["sprints", "short sprints"]),
    "Plyometrics": ("cardio", ["plyometrics", "jumps from standing pose", "single leg jumps",
                               "split squats jumps", "pogos"]),
    "Bouldering": ("cardio", ["bouldering"]),
    "Stretching": ("mobility", ["stretching", "stretch", "full body stretch"]),
    "Wrist Rehab": ("mobility", ["wrist rehab"]),
    "Animal Flow": ("mobility", ["animal flow on grass"]),
    "Movement Practice": ("mobility", ["movement"]),
}
ALIASES = {}
for canonical, (_, aliases) in CATALOG.items():
    ALIASES[canonical.lower()] = canonical
    for a in aliases:
        ALIASES[a] = canonical

# Lines that are not exercises.
SKIP = re.compile(r"^(workout 2026|next one should be|warm-?up sets|short warmup|small warmup|arm workout|"
                  r"hamstring (recovery|rehab)|5\.?$|core block|rest$)", re.I)
TITLE_ONLY = re.compile(r"^(upper( push| pull)?|lower|legs \+ core( \(next\))?)$", re.I)

NUM = r"\d+(?:[.,]\d+)?"


def to_float(s):
    return float(s.replace(",", "."))


def clean(line):
    line = line.replace(" ", " ").replace("`", "").replace("**", "").replace("~", "")
    line = re.sub(r"^#+\s*", "", line)
    line = re.sub(r"^\s*\d\.\s*", "", line)          # "1. Hex Squat"
    line = re.sub(r"^1(?=[A-Z][a-z])", "", line)        # "1Weighted Pull-up"
    line = line.replace("–", "-").replace("—", "-")
    return re.sub(r"\s+", " ", line).strip()


def parse_date(line):
    """Return (month, day, rest) if the line starts a new workout."""
    low = line.lower()
    m = re.match(rf"^{MONTH_RE}\.?\s*(\d{{1,2}})(?:st|nd|rd|th)?\b(.*)$", low)
    if m:
        return MONTHS[m.group(1)[:3]], int(m.group(2)), line[len(line) - len(m.group(3)):]
    m = re.match(rf"^(\d{{1,2}})(?:st|nd|rd|th)?\s*{MONTH_RE}\b(?:\s+{YEAR})?(.*)$", low)
    if m:
        return MONTHS[m.group(2)[:3]], int(m.group(1)), line[len(line) - len(m.group(3)):]
    return None


def split_parens(text):
    notes = re.findall(r"\(([^)]*)\)", text)
    return re.sub(r"\([^)]*\)", " ", text), [n.strip() for n in notes if n.strip()]


def parse_numbers(text):
    """Pull weight / sets / reps / time / distance out of a fragment.
    Returns (group dict, leftover text, extra notes)."""
    g = {}
    notes = []
    t = " " + text + " "

    # lbs -> kg ("73lbs", "~72.5pbs kg", "60lbs")
    def lbs(m):
        v = to_float(m.group(2))
        g["weight"] = round(v * 0.45359237, 1)
        notes.append(f"{m.group(1)}{m.group(2)} lbs on the machine")
        return " "
    t = re.sub(rf"(\+?)({NUM})\s*(?:lbs|pbs)(?:\s*kg)?", lbs, t, count=1, flags=re.I)

    def kg(m):
        g["weight"] = to_float(m.group(2))
        return " "
    if "weight" not in g:
        t = re.sub(rf"(\+?)({NUM})\s*(?:kg|lg)\b", kg, t, count=1, flags=re.I)

    def dist(m):
        v = to_float(m.group(1))
        g["meters"] = v if m.group(2).lower() == "m" else v * 1000
        return " "
    t = re.sub(rf"\b({NUM})\s*(km|k|m)\b(?!in)", dist, t, count=1, flags=re.I)

    def dur(m):
        v = to_float(m.group(1))
        g["seconds"] = int(v * 60) if m.group(2).lower().startswith("m") else int(v)
        return " "
    t = re.sub(rf"(?<![\d.])({NUM})\s*(min|minutes|sec|s)\b", dur, t, count=1, flags=re.I)
    # "65s 3x" = 3 sets of a timed hold
    if "seconds" in g:
        m = re.search(r"(?<![\d.])(\d+)\s*[x×](?!\s*\d)", t)
        if m:
            g["sets"] = int(m.group(1))
            t = t[:m.start()] + " " + t[m.end():]

    # sets x reps: "3x10", "2 × 12", "3x 15", "6x5"
    def sxr(m):
        a, b = int(m.group(1)), int(m.group(2))
        if a > 10 and b <= 5:          # "12x3" = 12 reps, 3 sets
            a, b = b, a
        elif a > 10:                   # "32 × 10" = weight × reps
            return m.group(0)
        g["sets"], g["reps"] = a, b
        if m.group(3):
            notes.append(f"{b}-{m.group(3)} reps")
        return " "
    t = re.sub(r"(?<![\d.])(\d+)\s*[x×]\s*(\d+)(?:\s*-\s*(\d+))?(?![\d.])\s*x?", sxr, t, count=1)

    # reps: "8x", "6-8x", "× 8", "× 6-8", "8 ×", "20 steps", trailing bare number
    def reps(m):
        lo, hi = m.group("lo"), m.group("hi")
        g["reps"] = int(lo)
        if hi:
            notes.append(f"{lo}-{hi} reps")
        return " "
    if "reps" not in g:
        t, n = re.subn(r"[x×]\s*(?P<lo>\d+)(?:\s*-\s*(?P<hi>\d+))?", reps, t, count=1)
        if not n:
            t, n = re.subn(r"\b(?P<lo>\d+)(?:\s*-\s*(?P<hi>\d+))?\s*(?:x|×|reps|steps)", reps, t, count=1)
    # "3x" after a time or rep count = number of sets
    m = re.search(r"\b(\d+)\s*x\b", t)
    if m and "sets" not in g and ("seconds" in g or "reps" in g):
        g["sets"] = int(m.group(1))
        t = t[:m.start()] + " " + t[m.end():]
    # bare number left over: weight if no weight yet and a rep count exists, else reps
    m = re.search(rf"(?<![\w.]){NUM}(?![\w.])", t)
    if m:
        v = to_float(m.group(0))
        if "weight" not in g and "reps" in g:
            g["weight"] = v
            t = t[:m.start()] + " " + t[m.end():]
        elif "reps" not in g and v == int(v) and v <= 100:
            g["reps"] = int(v)
            t = t[:m.start()] + " " + t[m.end():]
    return g, re.sub(r"\s+", " ", t).strip(), notes


def canonical(name):
    key = name.lower().strip(" -:,.")
    key = re.sub(r"\s+", " ", key)
    if key in ALIASES:
        return ALIASES[key]
    return None


def parse_exercise(text):
    """'hex squat 70kg 3x8 (felt ...)' -> entry dict, or None."""
    text, notes = split_parens(text)
    text = text.strip()
    # explicit "- hurts" / "- too painful" style suffix notes
    m = re.match(r"^(.*?[a-z])\s*-\s*([a-z][a-z ]+)$", text, re.I)
    if m and not re.search(r"\d", m.group(2)) and canonical(m.group(1)):
        text, notes = m.group(1), notes + [m.group(2).strip()]
    m = re.match(r"^([A-Za-z][A-Za-z \-+&']*?)(?=\s*(?:[-:]\s*)?(?:\+|\d|$))", text)
    name = m.group(1).strip(" -:") if m else ""
    rest = text[m.end():] if m else text
    if not name:
        # leading number: "4k run", "100 push ups", "8 min bike"
        m2 = re.match(rf"^((?:{NUM})\s*(?:k|km|min)?)\s+([A-Za-z].*)$", text)
        if not m2:
            return None
        name, rest = m2.group(2), m2.group(1)
        if re.fullmatch(r"\d+", rest):
            rest += "x"
    group, leftover, more = parse_numbers(rest)
    notes += more
    leftover = " ".join(w for w in leftover.split() if not re.fullmatch(r"[\d.]+(kg)?", w)).strip(" ,-:")
    if leftover and leftover.lower() not in ("x", "×"):
        notes.append(leftover)
    canon = canonical(name)
    if not canon:
        # try dropping trailing words ("bulgarian split squat dumbells", "abs crunches ... plate")
        words = name.split()
        for i in range(len(words) - 1, 0, -1):
            canon = canonical(" ".join(words[:i]))
            if canon:
                notes.insert(0, " ".join(words[i:]))
                break
    if not canon:
        return {"unknown": name, "raw": text}
    return {"exercise": canon, "groups": [group] if group else [], "note": "; ".join(dict.fromkeys(notes))}


def default_title(entries):
    cats = [CATALOG[e["exercise"]][0] for e in entries]
    if not cats:
        return "Workout"
    count = lambda *cs: sum(c in cs for c in cats)
    n = len(cats)
    lower, upper = count("legs", "core"), count("chest", "shoulders", "arms", "back")
    push, pull = count("chest", "shoulders"), count("back")
    if count("cardio", "mobility") >= n * 0.5:
        return "Cardio & Mobility"
    if lower >= n * 0.6:
        return "Lower Body"
    if lower >= 2 and upper >= 2:
        return "Full Body"
    if push >= 2 and pull >= 2:
        return "Upper Body"
    if push > pull:
        return "Upper Push"
    if pull > push:
        return "Upper Pull"
    return "Upper Body"


def parse(text):
    workouts = []
    cur = None
    pending = None       # entry waiting for "- Top set" style lines
    superset = None      # {"weight":..,"sets":..,"note":..}
    unknown = []
    prev_month = 0

    for raw in text.splitlines():
        line = clean(raw)
        if not line:
            superset = None
            continue
        if SKIP.match(line.lstrip("-* ")):
            continue

        # Special-case headers that don't parse on their own.
        d = parse_date(line)
        if line == "16":
            d = (9, 16, "")
        if line.lower().startswith("1st march upper"):
            d = (4, 1, "Upper")        # written after March 29, clearly April 1
        if d and cur and (d[0], d[1]) == (9, 14) and cur["date"] == f"{YEAR}-09-21":
            # "21st Sep 2026" header followed by a copy-pasted "sep 14" line
            continue
        if d:
            month, day, rest = d
            if month < prev_month:
                month = prev_month
            prev_month = month
            date = f"{YEAR}-{month:02d}-{day:02d}"
            rest = rest.strip(" -:,")
            rest = re.sub(r"^\s*suggestion\s*-?\s*", "", rest, flags=re.I)
            cur = {"date": date, "title": "", "notes": [], "entries": []}
            workouts.append(cur)
            pending = superset = None
            if rest:
                inner, pnotes = split_parens(rest)
                cur["notes"] += pnotes
                inner = inner.strip(" -,")
                single = canonical(inner)
                if single:          # "may 1 - bouldering"
                    cur["entries"].append({"exercise": single, "groups": [], "note": ""})
                elif inner and len(inner.split()) <= 4 and not inner.lower().startswith(("rest",)):
                    cur["title"] = inner.title() if inner.islower() else inner
                elif inner.lower() == "rest":
                    cur["rest"] = True
                elif inner:
                    cur["notes"].append(inner[0].upper() + inner[1:])
            continue
        if cur is None:
            continue

        if TITLE_ONLY.match(line):
            cur["title"] = re.sub(r"\s*\(next\)", "", line).title().replace("+", "&")
            continue
        if line.startswith("* ") or line.startswith("*"):
            body = line.lstrip("* ").strip()
            if pending is not None and re.match(r"^[+\d]", body):
                line = "- " + body
            else:
                cur["notes"].append(body[0].upper() + body[1:])
                continue
        if line.startswith("(") and line.endswith(")") and superset:
            superset["note"] += f" ({line[1:-1]})"
            continue

        m = re.match(r"^(.*?)\s+(\d+)\s*sets\s*:?$", line, re.I)
        if m and "superset" in m.group(1).lower():
            g, _, _ = parse_numbers(m.group(1))
            superset = {"weight": g.get("weight"), "sets": int(m.group(2)),
                        "note": "Superset with " + ("EZ bar" if "ez" in line.lower() else "barbell")}
            continue

        # "- Top set: 92.5kg × 6", "- Backoff: ...", "7x", "- Hanging leg raises: 2 × 12"
        if line.startswith("-") or (pending is not None and re.match(r"^[+\d]", line) and
                                    not re.match(r"^\d+\s*(k|km|min)?\s+[a-z]", line, re.I)):
            body = line.lstrip("- ").strip()
            label = None
            m = re.match(r"^(top set|backoff|1 backoff set)\s*:?\s*(.*)$", body, re.I)
            if m:
                label, body = m.group(1).lower(), m.group(2)
            named = re.match(r"^([A-Za-z][A-Za-z ()]+?)\s*:\s*(.*)$", body)
            if named and canonical(named.group(1)):
                e = parse_exercise(named.group(1) + " " + named.group(2))
                if e and "exercise" in e:
                    cur["entries"].append(e)
                    pending = None
                continue
            if pending is None:
                continue
            body, pnotes = split_parens(body)
            g, left, more = parse_numbers(body)
            notes = pnotes + more + ([left.strip(" ,")] if left.strip(" ,") else [])
            if label and "backoff" in label:
                notes.insert(0, "backoff")
            if g:
                pending["groups"].append(g)
            if notes:
                pending["note"] = "; ".join(filter(None, [pending["note"]] + notes))
            continue

        e = parse_exercise(line)
        if e is None:
            continue
        if "unknown" in e:
            unknown.append((cur["date"], line))
            continue
        if superset:
            g = e["groups"][0] if e["groups"] else {}
            if superset["weight"] is not None:
                g.setdefault("weight", superset["weight"])
            g.setdefault("sets", superset["sets"])
            e["groups"] = [g]
            e["note"] = "; ".join(filter(None, [superset["note"], e["note"]]))
        cur["entries"].append(e)
        pending = e if not e["groups"] else None

    return workouts, unknown


# ---------------------------------------------------------------------------
# Hand fixes for lines the heuristics can't read sensibly.
# ---------------------------------------------------------------------------
def entry(workouts, date, exercise, index=0):
    w = next(w for w in workouts if w["date"] == date)
    found = [e for e in w["entries"] if e["exercise"] == exercise]
    if len(found) <= index:
        print(f"FIX MISSING {date} {exercise}", file=sys.stderr)
        return {"groups": [], "note": ""}
    return found[index]


def fix(workouts):
    e = entry(workouts, "2026-02-27", "Shoulder Press")
    e["groups"] = [{"weight": 30, "reps": 2}, {"weight": 28, "reps": 4}]
    e["note"] = "Could not push more than 2 at 30kg, maybe tired after bench"
    e = entry(workouts, "2026-03-25", "Shoulder Press")
    e["groups"] = [{"weight": 30, "reps": 2}, {"weight": 28}]
    e["note"] = ""
    for d in ("2026-03-06", "2026-03-20"):
        e = entry(workouts, d, "Calf Raise")
        e["groups"] = [{"weight": 60, "reps": 10}]
        e["note"] = "+10kg resistance"
    e = entry(workouts, "2026-03-20", "Calf Raise")
    e["groups"] = [{"weight": 60, "reps": 10, "sets": 6}]
    for d in ("2026-09-07",):
        entry(workouts, d, "Squat")["groups"] = [{"weight": 50, "sets": 6, "reps": 5}]
        entry(workouts, d, "Shoulder Press")["groups"] = [{"weight": 22.5, "sets": 6, "reps": 5}]
    e = entry(workouts, "2026-03-24", "Step-up")
    e["note"] = "24 inch box"
    e = entry(workouts, "2026-04-15", "Step-up")
    e["note"] = "24 inch box"
    e = entry(workouts, "2026-05-08", "Sprints")
    e["groups"] = [{"meters": 100, "sets": 5}]
    e = entry(workouts, "2026-06-14", "Romanian Deadlift")
    e["groups"] = [{"weight": 50, "sets": 3, "reps": 10}]
    e["note"] = "30kg + bar"
    e = entry(workouts, "2026-02-21", "Box Jump")
    e["note"] = "30 inch box?"
    for w in workouts:
        for e in w["entries"]:
            if e["exercise"] == "Box Jump" and not e["note"] and w["date"] == "2026-05-15":
                e["note"] = "30 inch box"
                e["groups"] = [{"reps": 10}]
    e = entry(workouts, "2026-03-24", "Step-up")
    e["groups"] = [{"reps": 7}]
    e = entry(workouts, "2026-04-15", "Step-up")
    e["groups"] = [{"reps": 7}]
    e = entry(workouts, "2026-03-24", "Seated Cable Row")
    e["exercise"] = "Cable Pull-through"
    e = entry(workouts, "2026-03-29", "Barbell Row")
    e["groups"] = [{"weight": 80, "reps": 10}]
    e["note"] = ""
    e = entry(workouts, "2026-03-18", "Triceps Pushdown")
    e["groups"] = [{"weight": 32.9, "reps": 7}]
    e["note"] = "72.5 lbs on the machine; 7-9 reps"
    e = entry(workouts, "2026-03-18", "Katana Pull")
    e["groups"] = [{"weight": 14.5, "reps": 10}]
    e["note"] = "32 lbs on the machine; 10-12 reps"
    e = entry(workouts, "2026-05-09", "Movement Practice")
    e["note"] = "Handstands"
    next(w for w in workouts if w["date"] == "2026-02-21")["title"] = "Cardio & Mobility"
    # the second "june 25" in the log was a later session; give it its own day
    dupes = [w for w in workouts if w["date"] == "2026-06-25"]
    if len(dupes) == 2:
        dupes[1]["date"] = "2026-06-28"
        dupes[1]["notes"].append("Dated 'june 25' in the original log (second entry)")
    # rest days are not workouts
    workouts[:] = [w for w in workouts if not w.get("rest")]


TIMED = {"Plank", "Side Plank", "Copenhagen Plank", "Dead Hang", "Handstand"}
CARDIO = {"Run", "Bike", "Stairmaster", "Sprints", "Plyometrics", "Bouldering", "Stretching", "Wrist Rehab",
          "Animal Flow", "Movement Practice"}


def track(name):
    """How the app records the exercise: strength (kg x reps), time (hold), cardio (time + distance)."""
    return "time" if name in TIMED else "cardio" if name in CARDIO else "strength"


def finalize(workouts):
    used = set()
    for w in workouts:
        w["notes"] = " ".join(n if n.endswith(".") else n + "." for n in w["notes"])
        if not w["title"]:
            w["title"] = default_title(w["entries"])
        w["title"] = {"Upper": "Upper Body", "Lower": "Lower Body"}.get(w["title"], w["title"])
        for e in w["entries"]:
            e["note"] = e["note"].replace("bech", "bench")
        w["title"] = (w["title"].replace(" Focused", "").replace("Light Push Workout", "Light Push").replace("Lower Body + Core", "Lower Body & Core")
                      .replace("Legs And Core", "Legs & Core").replace("Holiday Workout", "Holiday")
                      .replace("Home Gym Workout", "Home Gym").replace("Plyometrics At Home", "Plyometrics"))
        for e in w["entries"]:
            used.add(e["exercise"])
            for g in e["groups"]:
                g.setdefault("sets", 1)
        w.pop("rest", None)
    exercises = [{"name": n, "category": CATALOG[n][0], "track": track(n)} for n in CATALOG if n in used]
    return {"version": 1, "exercises": exercises, "workouts": workouts}


def describe(e):
    parts = []
    for g in e["groups"]:
        s = []
        if "weight" in g: s.append(f"{g['weight']:g}kg")
        if "reps" in g: s.append(f"{g['reps']} reps")
        if "seconds" in g: s.append(f"{g['seconds']}s")
        if "meters" in g: s.append(f"{g['meters']:g}m")
        if g.get("sets", 1) > 1: s.append(f"x{g['sets']} sets")
        parts.append(" ".join(s))
    return f"{e['exercise']}: {' | '.join(parts)}" + (f"  [{e['note']}]" if e["note"] else "")


def main():
    workouts, unknown = parse(LOG.read_text())
    fix(workouts)
    data = finalize(workouts)
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(json.dumps(data, indent=1, ensure_ascii=False) + "\n")
    if "--report" in sys.argv:
        for w in data["workouts"]:
            print(f"\n{w['date']}  {w['title']}  {w['notes']}")
            for e in w["entries"]:
                print("   ", describe(e))
    for d, line in unknown:
        print(f"UNKNOWN {d}: {line}", file=sys.stderr)
    print(f"{len(data['workouts'])} workouts, {len(data['exercises'])} exercises -> {OUT}", file=sys.stderr)


if __name__ == "__main__":
    main()
