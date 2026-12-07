# Ritm test guide

Work through the three parts in order. For anything broken, cut off or odd, take a screenshot (**⌘S** in the Simulator saves one to the Desktop) and note the step number. Send everything together and it can be fixed in one batch.

Before starting, run these one at a time:

```bash
cd ~/Ritm-Application && git checkout -- Shared/Resources/Localizable.xcstrings && git pull
```

```bash
xcodegen generate && open Ritm.xcodeproj
```

Then press **⇧⌘K** (Clean Build Folder) and **⌘R**.

---

## Part A: Screen-by-screen pass (demo mode, no Firebase needed)

Log in with **"Developer: log in as admin (demo data)"**.

### How to switch language, dark mode and text size quickly
- **Arabic:** Product ▸ Scheme ▸ Edit Scheme… ▸ Run ▸ Options ▸ App Language ▸ **Arabic**, then ⌘R. Switch back with "System Language".
- **Dark mode and large text, without restarting:** while the app runs, click the **Environment Overrides** button in Xcode's debug bar (the icon with two sliders, near the bottom of the Xcode window). Turn on **Appearance ▸ Dark** and **Text ▸ Dynamic Type**, and drag the slider to the largest size.

### Do each round
| Round | Language | Appearance | Text size |
|---|---|---|---|
| 1 | English | Light | Default |
| 2 | English | Dark | Largest |
| 3 | Arabic | Light | Default |
| 4 | Arabic | Dark | Largest |

### Check these screens in each round
1. **Onboarding** (Settings ▸ Replay Intro): all 4 pages, animations, picking goals, "Start my journey".
2. **Login and sign-up** (log out first): animated background, Log In / Sign Up switch, all 3 sign-up steps, field errors, password strength meter, "Forgot password?".
3. **Today:** quote card, summary ring, category chips, goal cards, check-in button, empty state, completed challenges.
4. **Add / Edit goal:** category grid, day chips, stepper, reminder toggle, notification preview.
5. **Goal detail:** progress ring, stat tiles, history grid (tap past days), share button, archive, delete.
6. **Archived goals:** swipe to restore or delete.
7. **Challenges:** invitation card (accept and decline), active cards with check-in, results list.
8. **Challenge detail:** check-in, VS card (1 vs 1), leaderboard (tap a person to open their profile), team grade, Team Chat card, invite card (group).
9. **Results board** (the finished "No takeout spending" challenge): podium animation, confetti, share.
10. **Create challenge:** type cards, habit suggestions, duration, start day, picking friends.
11. **Team chat:** cheers bar, emoji burst, sending a message, a friend's reply, long-press to copy or delete.
12. **Friends:** profile card, invite-link card (WhatsApp and Share), requests, friends list, Challenge button, Add Friend search (`noura@demo.ritm`).
13. **Profile:** your profile and a friend's (Sara), Edit Profile (photo, bio, favorite habit, showcase).
14. **Insights:** week / month / year, charts, heatmap, best days, life areas, goal success rates.
15. **Achievements:** level card, milestones, badge grid, badge detail sheet, share.
16. **Celebration:** complete a goal milestone so the full-screen celebration appears.
17. **Settings:** Account, Cloud Backup (Back Up Now and Restore), Theme (try every theme; locked ones show a message), language row, notifications.
18. **Widgets:** add small, medium and large Home Screen widgets and Lock Screen widgets; tap a check button on a widget, then reopen the app.
19. **Invite links:**
    - Run each command in Terminal, one at a time:
      ```bash
      xcrun simctl openurl booted "ritm://invite/f/noura"
      ```
      ```bash
      xcrun simctl openurl booted "ritm://invite/c/water"
      ```
    - If `simctl` isn't found, run this first:
      ```bash
      sudo xcode-select -s /Applications/Xcode.app/Contents/Developer
      ```

**What to look for:** text cut off with "…", overlapping elements, text that's hard to read (especially in dark mode), English words left in the Arabic version, layout not flipped right-to-left in Arabic, buttons that don't respond, and anything that crashes.

---

## Part B: Connect real Firebase (about 15 minutes)

1. In `project.yml`, set `BUNDLE_ID_PREFIX` to your own (e.g. `com.ahmed`), then run:
   ```bash
   xcodegen generate
   ```
2. Go to [console.firebase.google.com](https://console.firebase.google.com) and choose **Add project ▸ "Ritm"**. Analytics is optional.
3. Choose **Add app ▸ iOS**. The bundle ID is your prefix plus `.Ritm` (e.g. `com.ahmed.Ritm`).
4. Download **GoogleService-Info.plist** and drop it into the `Ritm/` folder.
5. Go to **Build ▸ Authentication ▸ Get started ▸ Email/Password ▸ Enable**.
6. Go to **Build ▸ Firestore Database ▸ Create database**. Choose production mode and the closest location (e.g. `me-central2`, Dammam).
7. Publish the security rules and the invite page. Run these one at a time; `firebase use --add` asks you to pick your project:
   ```bash
   npm install -g firebase-tools
   ```
   ```bash
   firebase login
   ```
   ```bash
   firebase use --add
   ```
   ```bash
   firebase deploy --only hosting,firestore:rules
   ```
   No `npm`? Install Node first with `brew install node`.
8. Regenerate the project and open it:
   ```bash
   xcodegen generate && open Ritm.xcodeproj
   ```
   Then press **⌘R**. The login screen should **no longer** say "Online accounts aren't set up yet".

---

## Part C: Two real accounts talking to each other

Use two simulators, for example **iPhone 17 Pro** (person A) and **iPhone 17** (person B).

1. Run the app on simulator A. Change the run destination at the top of Xcode to simulator B and run again. Both keep running.
2. **Sign up** on A (e.g. `a@test.com`) and on B (e.g. `b@test.com`).
3. **Friend request:** on A, go to Friends ▸ ➕ and search for B's email ▸ Add. On B, pull to refresh Friends and accept. Both should list each other.
4. **Profiles:** on A, set a photo, bio and showcase. On B, open A's profile and check they appear.
5. **1 vs 1 challenge:** on A, create one with B. On B, accept the invitation. Both check in and see the scoreboard update after pulling to refresh.
6. **Chat:** both open Team Chat. Messages and cheers should appear **live** on the other simulator, and cheers should show in each phone's language.
7. **Invite link:**
   - Remove each other as friends (swipe in Friends).
   - On A, tap **Share** on the invite card ▸ Copy. The simulators share your Mac's clipboard.
   - On B, open Safari, paste the link and go. Tap **Open in Ritm ▸ Add Friend**. They should be friends again.
8. **Group invite link:** on A, create a group challenge with B and any third account. Copy the invite link from the challenge page and open it on a third account, or log out of B and sign up as C.
9. **Cloud backup:**
   - On A, add 2 goals and check them in. Then go to Settings ▸ Cloud Backup ▸ Back Up Now.
   - Delete the app from simulator A (long-press the icon ▸ Remove App), run again, and log in as A. The goals and check-ins should come back.
10. **Widgets with a real account:** add a widget on A and check it shows A's goals.

---

## What to send back

- Part A: screenshots plus step numbers for anything wrong (or "all good").
- Parts B and C: which steps worked, which didn't, and any red error message shown in the app or in Xcode's console (bottom right).
