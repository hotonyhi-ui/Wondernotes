# How to Install & Set Up Wondernotes

Welcome! This guide walks you through installing **Wondernotes** on your Mac and turning on the one permission it needs — **no technical background required**.

---

## Before You Start

Wondernotes works on:
- A **Mac with Apple Silicon** (M1, M2, M3, M4, or newer)
- **macOS 26.0 or later**

**Not sure what kind of Mac you have?**
1. Click the **Apple menu ()** in the top-left corner of your screen.
2. Click **About This Mac**.
3. Check that **Chip** says **Apple M1** (or M2, M3, M4…) and **macOS** says **26.0** or higher.

---

## Step 1: Download and Install Wondernotes

1. Go to the [Wondernotes Latest Release](https://github.com/hotonyhi-ui/Wondernotes/releases/latest) page.
2. Scroll down to **Assets** and click the file ending in **`.dmg`** (for example, `Wondernotes-1.2.0-macos-arm64.dmg`).
3. Wait for the download to finish, then open your **Downloads** folder and double-click the `.dmg` file.
4. A small window will open showing the **Wondernotes** icon and an **Applications** folder. **Drag the Wondernotes icon onto the Applications folder.**
5. Close that window. If you see a Wondernotes drive icon on your Desktop or in the Finder sidebar, you can right-click it and click **Eject**.

---

## Step 2: Open Wondernotes for the First Time

Because Wondernotes is a free, open-source indie app and isn't registered with Apple's paid notarization service, macOS will pause it the very first time you open it. This is normal and you only have to approve it once per version.

1. Open **Finder** and click **Applications** in the left sidebar.
2. Double-click **Wondernotes**.
3. A popup will appear saying **"Apple could not verify 'Wondernotes' is free of malware"**.

> **Important:** Click **Done** — do **NOT** click **Move to Trash**.

4. Click the **Apple menu ()** in the top-left corner and choose **System Settings…**.
5. In the left sidebar, click **Privacy & Security**.
6. Scroll down to the **Security** section. You will see a message saying Wondernotes was blocked to protect your Mac.
7. Click **Open Anyway**.
8. Click **Open Anyway** again to confirm, then enter your Mac login password (or use **Touch ID**).

Wondernotes will now open!

---

## Step 3: Allow Mac Audio Recording

Wondernotes records the sound playing through your Mac — like Zoom calls, online lectures, or videos.

> **Your privacy:** Wondernotes captures **playback audio only**. It **never** records your screen and **never** turns on your microphone. macOS simply puts system audio inside a permission called **Screen & System Audio Recording**.

When Wondernotes opens for the first time, its Welcome window will walk you through this:

1. Click **Allow & Open System Settings**.
2. In **System Settings → Privacy & Security → Screen & System Audio Recording**, find **Wondernotes** and turn the switch **ON**.
3. macOS will ask if you want to **Quit & Reopen** Wondernotes — click **Quit & Reopen**.
4. When Wondernotes opens back up, choose where you want your lecture notes saved (for example, **Documents/Lecture Notes**, **iCloud Drive**, or **Google Drive**).

You're ready to record your first lecture!

---

## Step 4 (Optional): Turn On Summaries

Wondernotes can create study summaries directly on your Mac using **Apple Intelligence** (your notes stay private on your device).

To check if Apple Intelligence is turned on:
1. Open **System Settings**.
2. Click **Apple Intelligence & Siri** in the left sidebar.
3. Make sure **Apple Intelligence** is turned **ON** (if your Mac supports it).

English and Mandarin work right away using Apple's built-in speech recognition. If you'd like extra offline models (for example, Cantonese), you can add them later inside Wondernotes under **Settings → Engines**.

---

## Stuck? Common Issues

### "I accidentally clicked Move to Trash."
No problem! Open **Trash** from your Dock, right-click **Wondernotes**, and choose **Put Back** (or open the `.dmg` file again and drag **Wondernotes** back into **Applications**). Then repeat [Step 2](#step-2-open-wondernotes-for-the-first-time) and click **Done**.

### "I don't see 'Open Anyway' in Privacy & Security."
Make sure you double-clicked **Wondernotes** inside **Applications** first and clicked **Done** on the popup. The **Open Anyway** button only appears right after macOS blocks a launch (for about an hour).

### "Wondernotes isn't in the Screen & System Audio Recording list."
1. In **System Settings → Privacy & Security → Screen & System Audio Recording**, scroll to the bottom of the list and click the **+** button.
2. Enter your Mac password or use **Touch ID** if asked.
3. Select **Applications → Wondernotes** and click **Open**.
4. Make sure the switch next to **Wondernotes** is turned **ON**.
5. Quit Wondernotes (**⌘Q**) and open it again.

### "The switch is already ON (or I just updated Wondernotes), and it still asks for permission."
Because each free public update isn't notarized, macOS can sometimes keep the *old* version's permission visually switched ON.
1. Open **System Settings → Privacy & Security → Screen & System Audio Recording**.
2. Turn the **Wondernotes** switch **OFF**, then back **ON**.
   *(If that still doesn't work, select Wondernotes, click the **−** button to remove it, then click **+** to add it again from **Applications**.)*
3. Quit Wondernotes (**⌘Q**) and reopen it.

### "My recording is silent / has no audio."
- Make sure audio is actually playing on your Mac and the source app (like Chrome, Safari, or Zoom) isn't muted.
- Double-check that **Wondernotes** is switched **ON** in **System Settings → Privacy & Security → Screen & System Audio Recording**.
- Remember that Wondernotes intentionally keeps your **microphone off** — it only records audio coming out of your Mac.

### "I skipped setup — how do I reopen the permission guide?"
Open Wondernotes and click **Help → Audio Permission Setup…** in the menu bar at the top of your screen, or go to **Wondernotes → Settings… → General → Permissions**.

---

<details>
<summary><strong>Advanced: Verify download checksum or use Terminal</strong></summary>

For users who prefer verifying the download or clearing the quarantine attribute manually instead of using **Open Anyway**:

1. Verify the published SHA-256 checksum against `SHA256SUMS` from the release page:

```bash
shasum -a 256 Wondernotes-<version>-macos-arm64.dmg
```

2. After dragging `Wondernotes.app` into `/Applications` and verifying the checksum, remove the quarantine flag:

```bash
xattr -dr com.apple.quarantine "/Applications/Wondernotes.app"
```

Do not disable Gatekeeper globally.

</details>
