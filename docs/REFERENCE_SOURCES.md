# GOL4 — Reference Sources

Catalog of every source consulted for G0. Access date for all live fetches: **2026-12-13**.

This project is a clean-room gameplay recreation. Sources are used to understand
*behavior*, not to copy assets. No ROM, extracted sprite, or music from the original
is committed to this repository (see `AGENTS.md`).

## Evidence classification legend

Used throughout `REFERENCE_SPEC.md` and `PARITY_MATRIX.md`:

| Class | Meaning |
|---|---|
| **VERIFIED** | Confirmed by direct measurement of the original game (emulator frame-stepping, RAM watch, or ROM disassembly) with reproducible evidence. **No entry is VERIFIED yet** — the original has not been executed in this environment (see Blockers). |
| **DOCUMENTED** | Stated by one or more reliable reference sources below. Transcribed values (stats, names) are DOCUMENTED-as-transcribed and still require in-game confirmation. |
| **ESTIMATED** | Inferred or approximated from documented behavior; not an exact original value. Must be replaced by measurement before parity claims. |
| **UNKNOWN** | Not established by any available source. Requires owner-provided measurement. |

**Screenshot-measured (G2):** a sub-class of DOCUMENTED. Geometry read by automated pixel
probes (`tools/measure_pitch.py --white/--zoom`) of published original-game frames (S21).
Reproducible from the owner's own captures; **not VERIFIED** because no emulator frame-stepping
/ RAM watch / ROM disassembly was performed in this environment. Still frames cannot yield
dynamic constants (pitch length, camera logic/speed); those stay UNKNOWN/ESTIMATED. Reference
frames are inspected offline for behavior/geometry only and are never committed (AGENTS.md).

## Source register

Reliability tiers: **P** = primary manual transcription; **E** = expert community guide;
**W** = encyclopedia (secondary, may contain errors); **A** = aggregator/database; **V** = video.

| ID | Tier | Source | URL | What it provides | Access |
|---|---|---|---|---|---|
| S1 | P | kunio.pl — *instrukcja* (manual, Polish) | https://www.kunio.pl/index.php?go=games/famicom/kunio-kun_no_nekketsu_soccer_league/manual | Controls table (with/without ball, ground/air), main menu & modes, player counts, difficulty, match conditions (stadium/surface/condition), weather menu, locker room menu, strategy options, gifts/items table, standings & points-per-win table, stadium surfaces | Fetched OK |
| S2 | P | kunio.pl — *poradnik* (guide, Polish) | https://www.kunio.pl/index.php?go=games/famicom/kunio-kun_no_nekketsu_soccer_league/guide | Super Shot / Power Shot input sequences, play-zone ranks A–D, personality types, surface×weather speed tables, full roster stats for all 13 teams | Fetched OK |
| S3 | P | kunio.pl — *kody* (cheats, Polish) | https://www.kunio.pl/index.php?go=games/famicom/kunio-kun_no_nekketsu_soccer_league/cheats | Cup-phase password, "all players hissatsu" pause code, sound test, 4-player absolute pause, two documented glitches | Fetched OK |
| S4 | E | GameFAQs — Falanx, *Move List and Guide* v1.0 (2008-09-01) | https://gamefaqs.gamespot.com/nes/570716-kunio-kun-no-nekketsu-soccer-league/faqs/53977 | Modes, scoring/goalie rules, strategy screen, weather/terrain, full control map, special-move ID table (00–12, FF), Nekketsu stats, mood index RAM `0x05d0` (0–15) | Direct = Cloudflare 403; text retrieved via Exa search cache |
| S5 | E | GameFAQs — RCREX, *Guide and Walkthrough* v1.0 (2004-04-29) | https://gamefaqs.gamespot.com/nes/570716-kunio-kun-no-nekketsu-soccer-league/faqs/30061 | Title/practice screen, controls, story-mode flow, difficulty, technique tips (header/flip/double-team shots) | Direct = Cloudflare 403; via Exa cache |
| S6 | W | ja.wikipedia — くにおくんの熱血サッカーリーグ | https://ja.wikipedia.org/wiki/くにおくんの熱血サッカーリーグ | Staff, 1–4 players, difficulty (easy disables special shots), stat types & run ranks A–D, mood/meeting, per-team formations, behaviors, victory celebrations, team strength tiers | Direct = 403; via Exa cache |
| S7 | W | es.wikipedia — Kunio-kun no Nekketsu Soccer League | https://es.wikipedia.org/wiki/Kunio-kun_no_Nekketsu_Soccer_League | Match length (2×2 min), no referee, set pieces, own-area penalty rule, formations, locker room, mode player counts. **Contains errors** (see Conflicts) | Via Exa cache |
| S8 | W | ru.wikipedia — Kunio-kun no Nekketsu Soccer League | https://ru.wikipedia.org/wiki/Kunio-kun_no_Nekketsu_Soccer_League | Detailed weather effects (wind/lightning/tornado/rain), wet-ball mass, electrified ball, mud, skill categories, "15 wins" claim (conflicts) | Via Exa cache |
| S9 | P | setsumei.cloudfree.jp — Japanese manual transcription | https://setsumei.cloudfree.jp/famicom/nekketsusoccerleague/nekketsusoccerleague.html | Context controls, jump/hyper-dash/heel-lift/feint/diving-header/overhead, special-shot & hyper-shot timing, keeper tornado punch | Via Exa cache |
| S10 | P | w.atwiki.jp — famicomall page 883 | https://w.atwiki.jp/famicomall/pages/883.html | Japanese control tables (basic, with ball, dash-dribble, teammate/enemy commands, free ball, combine, keeper) | Via Exa cache |
| S11 | E | ffsky.cn — 1LifeClear detailed guide (Chinese) | http://1lifeclear.ffsky.cn/56.htm | Exact move inputs (Bakuretsu, Tsubame, Hissatsu Dribble, Tornado Punch/Kick, Drill, Triple Accel), hyper-shot electrification, difficulty effects on special-shot success, no-direction rule for special shot | Via Exa cache |
| S12 | E | GAMEX — gamex.jp/famicom-title/3153 | https://gamex.jp/famicom-title/3153 | Aerial special-shot timing (jump apex + B), "hissatsu OK" pause code (A×3,B,A×3,B,A×7), effect expires at half-time | Via Exa cache |
| S13 | A | StrategyWiki | https://strategywiki.org/wiki/Kunio-kun_no_Nekketsu_Soccer_League | Overview, 1–4 players, sequel to Nintendo World Cup, 2020 Retro Brawler Bundle localization, ToC (Gameplay/Teams/Walkthrough/Passwords) | Direct = Cloudflare 403; via Exa cache |
| S14 | A | OpenRetro / GameGear Archive | https://openretro.org/game/6488835d-6bf4-4c3d-9675-be48857428a7 | 1–4 simultaneous players, side-scrolling court, dash/jump addition, weather/courts, league+vs+PK, ROM 256 KB | Via Exa cache |
| S15 | A | RetroAchievements — game 2752 | https://retroachievements.org/game/2752 | Community lineup/formation discussion (confirms 2-2-1 usable), strategy option effects | Via Exa cache |
| S16 | E | famibou520h.g1.xrea.com — strategy page | http://famibou520h.g1.xrea.com/index26.htm | Confirms exactly three formations: 2-1-2, 2-2-1, 1-2-2; 4-player tactics | Via Exa cache |
| S17 | A | Obscure Video Games — review (2013-07-10) | https://obscurevideogames.com/2013/07/10/nekketsu-soccer-league-review-nes/ | Control summary, jump-on-teammate/ball, super shot on aerial B | Via Exa cache |
| S18 | V | YouTube — owner-specified reference video | https://www.youtube.com/watch?v=JEgIXNMZ-Q0 | Intended visual reference for motion/animation/parity. **Content not viewable by agent**; identity/title unconfirmed | Page reachable; video not analyzable |
| S19 | A | DataCrystal — RAM/ROM map | https://datacrystal.tcrf.net/wiki/Kunio-kun_no_Nekketsu_Soccer_League | Needed for measurement (RAM addresses, text table). **Not retrieved** | Cloudflare 403 — blocker |
| S20 | W | en.wikipedia — River City (series) | https://en.wikipedia.org/wiki/River_City_(video_game_series) | Confirms JP release 1993-04-23, Famicom, sequel to Soccer Story | Via Exa cache |
| S21 | V | kunio.pl — game gallery (native 256×240 frames) | https://www.kunio.pl/index.php?go=games/famicom/kunio-kun_no_nekketsu_soccer_league/manual | Published original-game screenshots (title, left/right goal, midfield, grass/dirt/sand). Used for G2 screenshot-measured presentation geometry only | Fetched OK (G2); frames inspected offline, NOT committed |

## Access blockers

- **Cloudflare bot challenge** on `gamefaqs.gamespot.com`, `strategywiki.org`,
  `datacrystal.tcrf.net`, and (direct) `ja/ru.wikipedia.org`. The FAQ/wiki *text* was
  obtained through the Exa search integration's cached content, which is sufficient for
  DOCUMENTED findings but is **not** a substitute for primary measurement.
- **No original game execution.** No ROM is present, no emulator was run, and committing
  commercial ROMs/assets is prohibited. Therefore every pixel-, frame-, and physics-constant
  finding is **UNKNOWN** pending owner-provided emulator evidence (see `MASTER_PLAN.md`
  § Measurement Strategy).
- **Video (S18)** cannot be watched frame-by-frame by the agent. It is retained as a
  visual cross-check; the owner must supply timestamps/measurements for any claim sourced to it.

**G3 research access note (2026-12-13):** for G3 the accessible primary sources were re-fetched
directly: kunio.pl manual (S1) and guide (S2) returned OK and re-confirm the ground control chain
(walk / double-tap run / continuous-press sprint / A+B jump / double-tap A+B double jump) and the
run-rank surface×weather speed ordering. The Japanese manual transcription (S9), atwiki control
tables (S10), ffsky guide (S11) and DataCrystal (S19) now return a sandbox **network-approval gate**
(HTTP 403 "Approval required for <host>") and could not be re-fetched; their G0 Exa-cache
transcriptions stand as the DOCUMENTED basis. The web-search integration also returned 403. No
emulator was run and no ROM is present, so **no G3 numeric constant is measured**; all movement
tuning is reference-informed ESTIMATED provisionals (measurement queue #2). Reference stills (S21)
were studied offline for sprite pose character only and are never committed.

**G4 research access note (2026-12-14):** for G4 the accessible primary sources were re-fetched
directly: kunio.pl manual (S1) returned OK and re-confirms the with-ball context map (A pass /
B shoot / toward-goal+A+B = lift over the head / diagonal D-pad = feint), the free-ball A slide /
B elbow, and the aerial pass/shoot/header/overhead; kunio.pl guide (S2) returned OK and re-confirms
the Super Shot standing sequence (float → jump to apex → kick) and the **sprint-jump-WITH-ball**
variant, plus team steal/dribble tendencies (Senegal slide, England dribble, Korea lifted-ball shots,
Cameroon body-stop). S9/S10/S11/S19 still return the sandbox **network-approval gate** (HTTP 403
"Approval required for <host>") and could not be re-fetched; their G0 Exa-cache transcriptions stand
(heel-lift f/b+A+B, u/d+A+B jump-with-ball, slide-tackle steal). No emulator was run and no ROM is
present, so **no G4 numeric constant is measured**; all ball tuning is reference-informed ESTIMATED
provisionals (measurement queue #3). Reference stills (S21) were studied offline for ball/pose
character only and are never committed.

**G5 research access note (2026-12-14):** for G5 the accessible primary sources were re-fetched
directly: kunio.pl manual (S1) returned OK and re-confirms the strategy screen (formations
2-1-2 / 1-2-2 / 2-2-1; Nekketsu optimal slot order 9,10,11,5,3,12), the 6-team versus list and the
two-half match flow; kunio.pl guide (S2) returned OK and re-confirms 6 players per side (5 field +
1 GK), per-team default tactics (Nekketsu/Korea 2-1-2) and the transcribed roster stats; the
kunio.pl review re-confirms the one-captain control model with commandable/AI teammates. The S21
gallery frames (02–06) were studied offline for the **HUD layout** (three panels: own-team player
cards + ▶ switch arrow, centre half-flag + count-up clock + mini pitch, opponent cards; message
line; full-band GOAL!) — screenshot-measured DOCUMENTED character, never committed. S9/S10/S11/S19
still return the sandbox **network-approval gate** (HTTP 403 "Approval required"); the web-search
integration also returned 403. Their G0 Exa-cache transcriptions stand. No emulator was run and no
ROM is present, so **no G5 numeric constant is measured**; all match/AI/keeper/combat tuning is
reference-informed ESTIMATED provisionals (measurement queues #1/#3/#4/#6).

## Conflicting sources (must be resolved by measurement)

1. **Selectable formations.** S1/S2/S16 and community sources give **2-1-2, 1-2-2, 2-2-1**.
   S7 (es.wikipedia) claims **2-1-2, 1-2-2, 3-1-1**. Weight of evidence favors
   **2-1-2 / 1-2-2 / 2-2-1**; `3-1-1` is treated as a source error. → CONFIRM in-game (G2/G6).
2. **Playoff qualification.** S4: **≥16 wins AND 70 points**. S8: **~15 wins**.
   S7: **~30 victories**. S1: **70 points** threshold (points per win vary by difficulty/team).
   These are inconsistent. → CONFIRM exact wins/points gate and bracket (G17).
3. **Match-mode player count.** S7 says **2–6 players**; S1/S4/S6/S13/S14 say **1–4**
   (league 1–2, vs 2–4, PK 1–2). The "6" appears to be a co-op controller miscount.
   → Treat **1–4** as authoritative; CONFIRM (G18).
4. **Roster size / extra teams.** S7 lists additional teams (North Korea, Myanmar, Surinam)
   not present in S1/S2/S4/S6. Authoritative roster = **Nekketsu + 12 nations = 13 teams**.
   → Extra es.wikipedia teams treated as erroneous; CONFIRM roster (G13).
5. **Transcribed stat/name differences.** S2 vs S4 differ on some names/positions/values
   (e.g. `Tsunewo`/`Tsuneso`/`つねを`, Onitake MF vs "pomocnik", Carlos special-move set,
   Italy formation 1-2-2 in S2 vs 2-2-1 in S6). → In-game RAM values are authoritative (G13).
6. **Special-shot terminology.** "Super Shot", "Power Shot", "Hyper Shoot", "hissatsu shoot"
   are used inconsistently across S2/S4/S9/S11/S12. Working definitions are normalized in
   `REFERENCE_SPEC.md` §9; exact trigger windows/probabilities remain UNKNOWN.

## Citation convention

Findings cite source IDs, e.g. `[S4 §2b]`, `[S1 manual]`, `[S6 ja.wiki]`.
Where sources disagree, both are cited and the conflict is logged above and in the spec.