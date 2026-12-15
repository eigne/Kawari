# Hosting a match for friends

How to run the server so up to eight friends can play the Feast together over
the internet. The players' side is in the player kit's own `README.md`
(`tools/feast-kit/player/README.md`).

Everyone, the host included, plays on the current retail client, **7.58h1
(2026.11.25)**, with their own copy of the game. Kawari's acceptable-use
policy allows playing with friends you know, but not running a public server.

## How it fits together

```text
friend's PC ── Tailscale (private network) ──> your PC: kawari-run
  Astra + game + Feast HUD                     ports 21058-21063
```

- **Tailscale** gives your PC a private address (`100.x.y.z`) that only people
  you share it with can reach. You don't forward any ports on your router.
- **The server** gives each client the address of the next service, so every
  `server_name` in `config.yaml` must be that Tailscale address, not
  `localhost`.
- **Players** download that configuration into Astra, run the kit's installer
  (data patches, HUD, Dalamud), and log in.

## 1. Tailscale

1. Install Tailscale on the server PC and sign in. Your machine's address is
   on the admin console's Machines page (for example `100.64.0.10`).
2. For each friend: **Share…** on the machine, then send them the invite.
   Share the machine rather than inviting friends into your tailnet. That way
   they see only this PC, not your other devices.

> **Privacy:** people you share with can see the Tailscale account that owns
> the machine, including its email address. If you'd rather they didn't, sign
> this PC into a separate Tailscale account made for hosting.

## 2. The server configuration

Add this to `config.yaml` (next to `filesystem:`), with your address in place
of `100.64.0.10`:

```yaml
frontier:
  server_name: http://100.64.0.10:21058
login:
  server_name: http://100.64.0.10:21060
patch:
  server_name: http://100.64.0.10:21061
web:
  server_name: http://100.64.0.10:21062
lobby:
  server_name: 100.64.0.10
world:
  server_name: 100.64.0.10
```

Leave `admin` alone; it stays on localhost. The server also reaches its own
login service through `login.server_name`, so Tailscale must be running
whenever the server is.

Allow the game ports through Windows Firewall, from Tailscale addresses only.
Run this once in an administrator PowerShell:

```powershell
New-NetFirewallRule -DisplayName "Kawari (Tailscale)" -Direction Inbound -Protocol TCP -LocalPort 21058-21063 -RemoteAddress 100.64.0.0/10 -Action Allow
```

Anyone you share the machine with can also open
`http://<address>:21060/_private/users`, which lists account names, but not
passwords. That's fine among friends; just don't share the machine with anyone
else.

## 3. Your own game

1. **Data patches.** Check your install:

   ```powershell
   python tools/feast-map/feast_status.py --game "C:\Program Files (x86)\SquareEnix\FINAL FANTASY XIV - A Realm Reborn\game"
   ```

   - **`duty`**: nothing to do.
   - **`map`**: a game update replaced some pages. Prepare the rest with
     `prepare_feast_duty.py`, then install with `Install-FeastDuty.ps1`; see
     [Setting up](setup.md).
   - **`none`**: do both steps from [Setting up](setup.md).

   Close the game, Astra and Kawari before installing.
2. **Dalamud.** In Astra's profile settings, set Dalamud's channel to
   **Stable**. The old `local` build was for the previous game version.
3. **The HUD** stays registered from its build folder, so `dotnet build -c
   Release` in `tools/feast-hud` is all you need after changes.

Don't run the player kit's installer on the host PC. It would point Dalamud at
a copy of the HUD instead of your build folder.

## 4. Start the server

From the repository root:

```powershell
cargo run --release --bin kawari-run
```

Use the release build for eight players; the debug build is much slower.
Check that it's reachable: <http://100.64.0.10:21062> should open from another
Tailscale device.

## 5. Send the player kit

```powershell
powershell -ExecutionPolicy Bypass -File tools\feast-kit\Build-PlayerKit.ps1 -HostAddress 100.64.0.10
```

This builds the HUD and writes `target/feast-player-kit.zip`, about 130 KB.
Send it to each player, along with their Tailscale invite. It contains:

- the installer;
- the data patch tools;
- the HUD;
- a `README.md` with your address filled in.

The recovered match-header textures aren't included, because they're game
assets; players see everything except the match header.

## 6. Give everyone the Feast commands

Kawari only gives debug rank to the first character created on a server, and
the Feast commands need it. Once your friends have created their characters:

```powershell
python tools/feast-kit/grant_debug_rank.py
```

Run it without arguments first to list characters and their ranks. Then stop
the server and grant the rank to everyone, or to named characters:

```powershell
python tools/feast-kit/grant_debug_rank.py --all
```

```powershell
python tools/feast-kit/grant_debug_rank.py "First Last" "Other Name"
```

Then start the server again and ask everyone to log back in.

## 7. Before match day

Do a **dry run with one friend** first: they install the kit, log in, and you
both enter the Wolves' Den (`!feast den`) and spar. That catches address,
firewall and install problems while there's time to fix them.

## 8. Running a match

1. Form a party of eight. The first four in the party list are one team, the
   rest the other.
2. The leader types `!feast`, and everyone accepts the duty pop.
3. `!feast teams` shows the teams, `!feast swap 2 6` exchanges two players,
   and `!feast start` begins.
4. After a result, use `!feast restart` for the next match, or `!feast leave`.

The full list is in [Commands](commands.md).

## When FFXIV patches

Everything is pinned to one client build, so after a game update nobody can
connect until the server, the HUD and the data patches are ported. See
[Updating to a new client](known-gaps.md#updating-to-a-new-client-version).
Then rebuild and resend the kit. Ask players not to update the game before a
planned session, if a patch is due.
