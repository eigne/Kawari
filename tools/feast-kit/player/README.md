# The Feast: player quick start

You're joining a private FFXIV server for the Feast, the old PvP mode. Setup
takes about 15 minutes, and you only do it once.

**You need:** Windows, your own copy of FFXIV, updated to the current patch
(**7.58h1**, game version 2026.11.25), and this folder.

The server is at **{{HOST}}**. Only you and the host's other friends can
reach it, through Tailscale.

## 1. Join the host's network

1. Install [Tailscale](https://tailscale.com/download) and sign in. Any
   account works.
2. Accept the share invite the host sent you.
3. Check it works: open <http://{{HOST}}:21062> in your browser. You should
   see the Kawari page.

## 2. Make a server account

On <http://{{HOST}}:21062>, choose **Register**. Pick a new username and
password. **Don't use your Square Enix login.**

## 3. Set up Astra

Astra is the launcher that connects you to this server.

1. Install [Astra](https://xiv.zone/astra) and open it.
2. Add a profile, and set its game path to your FFXIV install.
3. **Settings → General:** tick **Show Developer Settings**.
4. **Settings → Accounts:** add an account with the username from step 2.
   Open it, then go to the **Developer** tab.
5. Set **Server URL** to `http://{{HOST}}:21062` and press **Download
   Configuration**. The server fields fill in by themselves.
6. **Close Astra.**

## 4. Install Python (once)

The data patches are Python scripts. In PowerShell:

```powershell
winget install Python.Python.3.12
```

## 5. Run the installer

Double-click **`Install-Feast.cmd`** in this folder. Say **Yes** when Windows
asks for administrator rights; the game is under Program Files.

It:
- checks your game version;
- adds the Feast arena and duty back into your game data (it keeps backups);
- installs the Feast HUD plugin;
- turns on Dalamud in Astra.

Each line should end in **OK**. If you see an error, send the host a
screenshot.

## 6. Log in

1. Open Astra and log in with your server account. The first launch downloads
   Dalamud, which takes a minute.
2. Create a character.
3. **Tell the host your character's name.** They need to give it permission to
   use the Feast commands, then you log out and back in.

Type `/xlplugins`, open **Dev Tools**, and find **Kawari Feast HUD**. If
Dalamud left it disabled on first launch, turn it on there.

## 7. Get a job ready

Type these in chat. Pick **one** job:

| Role | Commands |
|---|---|
| Tank: Warrior | `//gm lv 90`, `!classjob 3`, `!classjob 21`, `!item Weathered War Axe` |
| Healer: White Mage | `//gm lv 90`, `!classjob 6`, `!classjob 24`, `!item Weathered Cane` |
| Caster: Black Mage | `//gm lv 90`, `!classjob 7`, `!classjob 25`, `!item Weathered Scepter` |
| Melee: Samurai | `!classjob 34`, `!item Bokuto` |

Equip the weapon, then the soul crystal (both are in your inventory).

**Practice:**
- `!feast den` takes you to the Wolves' Den.
- `/feastactions` chooses your PvP actions.
- `!feast dummies 1` spawns a target.
- `!feast leave` leaves.

## 8. Play

Accept the host's party invite. When the leader types `!feast`, accept the
duty pop. The host sorts the teams and starts the match.

## Undo

To put your game data back (do this before you play on official servers),
close the game and Astra, then double-click **`Restore-Feast.cmd`**.

## If something goes wrong

- **"Your game is version ..."**: update the game with the official
  launcher, or wait for the host's new kit if FFXIV has patched since.
- **"Close astra first"**: Astra is still running. Check the system tray.
- **"Python 3.9 or newer is needed"**: do step 4, then open a new window.
- **Astra can't connect**: make sure Tailscale is connected and the page in
  step 1 opens.
- **The HUD isn't there**: in Astra's profile settings, Dalamud should be on,
  with the **Stable** channel. Run the installer again.
- **"Not enough GM rank" or the commands do nothing**: the host hasn't given
  your character permission yet (step 6).
