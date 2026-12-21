# Peacock for Hitman WOA — macOS Installer

Run Hitman World of Assassination **completely offline** on macOS using [Peacock](https://github.com/thepeacockproject/Peacock) — the community server emulator.

No IOI account needed. All missions, elusive targets, and escalations available permanently. All items unlocked from the start. All locations (H1, H2, H3) playable without Access Passes.

---

## What is Peacock?

Peacock is an open-source server emulator that replaces IOI's online servers locally. This installer automates the entire setup for macOS (Apple Silicon & Intel).

---

## Requirements

- macOS 12 or later
- [Node.js](https://nodejs.org) (LTS version) — download and install before running
- Python 3 (`python3` on `PATH`) for profile setup and diagnostics
- Hitman World of Assassination (Steam, native Mac version)
- Internet connection for the one-time installation (~80 MB download)

The scripts use the Node.js and Python standard libraries. There are no npm or pip packages to install for this repository.

---

## Installation — 2 steps total

### Step 1 — Install (once)
Double-click **`1_INSTALL.command`**

The installer will automatically:
- Download Peacock v8.11.0
- Generate a private SSL certificate for `*.hitman.io`
- Add the certificate to your macOS System Keychain
- Redirect Hitman's domains to localhost via `/etc/hosts`
- Create your player profile with all DLCs unlocked
- Unlock all weapons, suits, shortcuts, and freelancer masteries
- Pre-cache elusive target thumbnails

You will be asked for your **admin password once** (needed to modify `/etc/hosts` and trust the SSL certificate).

> ⚠️ macOS may warn "this file is from an unknown developer" on first open.  
> Right-click → **Open** → **Open** to bypass Gatekeeper.

### Step 2 — Play (every time)
Double-click **`2_START.command`**, enter your admin password, then launch Hitman WOA.

Keep the Terminal window open while playing. Close it with **Ctrl+C** when done.

---

## What gets unlocked

| Feature | Status |
|---|---|
| All story missions (H1, H2, H3) | ✅ No Access Pass needed |
| All DLC locations (New York, Haven, etc.) | ✅ No Access Pass needed |
| All elusive targets — permanently | ✅ |
| All escalation contracts | ✅ |
| All weapons & equipment | ✅ Unlocked from start |
| All suits | ✅ Unlocked from start |
| All map shortcuts | ✅ Unlocked from start |
| All freelancer masteries | ✅ Unlocked from start |
| Challenges & XP progression | ✅ Tracked locally |

---

## Troubleshooting

**Game shows "Offline" after starting servers**

Run **`3_DIAGNOSE.command`** — it checks every component and tells you exactly what's wrong.

Most common cause: the SSL certificate isn't trusted. Fix:
1. Open **Keychain Access** → search for **"Hitman Peacock CA"**
2. Double-click it → **Trust** → **SSL: Always Trust**

Or reinstall the certificate:
```bash
sudo security add-trusted-cert -d -r trustRoot -p ssl \
  -k /Library/Keychains/System.keychain ssl/hitman-ca.crt
```

**Log shows "Failed to get entitlements from Steam: 500"**

This is a **warning only** — not a real error. The game should still work. Peacock uses the locally configured DLCs, not Steam's response.

**DNS not redirecting (game still contacts IOI servers)**

```bash
sudo dscacheutil -flushcache && sudo killall -HUP mDNSResponder
```

---

## Known limitations

- **"Peacock's dynamic resource package has not been loaded"** — A cosmetic popup that appears once on the hub screen. Click **Cancel** to dismiss. Does not affect gameplay.
- Leaderboards are local only (no real IOI account).
- The official Peacock Patcher (`.exe`) is Windows-only — this installer is the Mac equivalent.

---

## How it works

Hitman WOA on Mac uses plain HTTP to contact `*.hitman.io` servers. This installer:

1. Redirects all `*.hitman.io` DNS queries to `127.0.0.1` via `/etc/hosts`
2. Runs **Peacock** (the server emulator) on port 3000
3. Runs an **auth proxy** on port 80 that automatically injects valid JWT tokens into every game request
4. Runs an **HTTPS proxy** on port 443 for SSL-encrypted requests

The proxy approach is necessary because the official Peacock Patcher only patches Windows executables. On Mac, the proxy handles authentication transparently.

---

## File overview

```
Peacock-Mac/
├── 1_INSTALL.command   ← Run once to install
├── 2_START.command     ← Run before every play session
├── 3_DIAGNOSE.command  ← Run if something doesn't work
├── STOP.command        ← Stop all servers
└── tools/
    ├── auth-proxy.js        ← Injects JWT tokens, fills in Peacock menu text
    ├── https-proxy.js       ← SSL termination proxy
    └── setup-profile.py     ← Sets DLC IDs in player profile
```

After installation, Peacock is downloaded into `Peacock/` and your SSL certificate is stored in `ssl/` (the CA signing key is deleted, see Security below). Your unique player ID is saved in `.config.json`.

**Updating Peacock:** pull the latest version of this repo and run `1_INSTALL.command` again. It upgrades Peacock in place and keeps your profile (`Peacock/userdata/`) and images. The previous version is kept in `Peacock-old/` as a backup.

---

## Uninstall

1. Remove the `/etc/hosts` entries (lines between `# Peacock Hitman WOA` markers)
2. Remove the certificate: open **Keychain Access** → search "Hitman Peacock CA" → delete
3. Delete the `Peacock-Mac` folder

---

## Credits

- [Peacock Project](https://github.com/thepeacockproject/Peacock) — the actual server emulator
- [thepeacockproject.org](https://thepeacockproject.org) — documentation and wiki
- This installer was built with [Claude Code](https://claude.ai/code) (Anthropic)

---

## Security & transparency

This repository contains shell, JavaScript, and Python source. The installer downloads the Peacock release separately.

- **Local only:** Peacock and both proxies listen on `127.0.0.1`, so other devices on your network can't reach them, and the macOS firewall doesn't need to be changed.
- **No reusable CA key:** macOS trusts the "Hitman Peacock CA" for HTTPS, so the installer deletes the CA's private key (`ssl/hitman-ca.key`) as soon as it has signed the `*.hitman.io` certificate. Nobody can use it later to forge a certificate for another website. The certificate is valid for 397 days. `2_START.command` warns 14 days before it expires; run `1_INSTALL.command` again to renew it. That creates a new CA, replaces the old one in Keychain, and deletes the new key too.

**VirusTotal scan:** [v1.6 scan results](https://www.virustotal.com/gui/file/9a09021868bc219506fcb888aa60bbdd49b785a14c052ad27a121d050d7f3936/detection). The scanned zip is the source of commit `e4a6744` (SHA-256 `9a09021868bc219506fcb888aa60bbdd49b785a14c052ad27a121d050d7f3936`). To rebuild it yourself, run `git archive --format=zip --prefix=peacock-mac-hitman/ -o check.zip e4a6744` and compare with `shasum -a 256 check.zip`.

> This project is for personal offline use only. You must own Hitman WOA on Steam to use this.
