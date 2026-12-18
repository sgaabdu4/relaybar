<div align="center">

<img src="Resources/AppIcon.png" alt="Relaybar icon" width="128">

# Relaybar

**Every Claude, Codex and Antigravity account. One menu bar.**

See how much of each Claude, Codex and Antigravity limit is left, live, for every account on your Mac.

[![Download the latest release](https://img.shields.io/badge/download-latest%20release-0a84ff)](https://github.com/sgaabdu4/relaybar/releases/latest)
![macOS 14 or later](https://img.shields.io/badge/macOS-14%2B-black)
[![MIT licence](https://img.shields.io/badge/licence-MIT-blue)](LICENSE)

**[Download the latest release](https://github.com/sgaabdu4/relaybar/releases/latest)**

<img src="docs/hero.jpg" alt="Relaybar in the menu bar with four colour-tagged accounts and the open menu" width="900">

</div>

## Watch it work

See the limits of each account, add a second account, then combine them so T3 Code and Terminal use them as one. All names are sample accounts.

https://github.com/user-attachments/assets/f0c0e5cb-938e-400f-9646-fde2bbc38fcd

## Why Relaybar

- **Know which account has room.** The 5-hour session and weekly limit of every account, at a glance.
- **Tell accounts apart instantly.** Each one gets its own colour and a short tag, such as WK or CL.
- **Add an account in one click.** Sign in through your browser. Relaybar sets up the rest.
- **Tiny and native.** About 15 MB of memory and almost no CPU. Pure Swift and AppKit.

## Read it at a glance

| You see | It means |
| --- | --- |
| Top number | Session (5-hour) limit left, in % |
| Bottom number | Weekly limit left, in % |
| Light red number | 10% or less left |
| `…` | Waiting for the first numbers |
| **Login expired** in the menu | Use that account once in Claude or Codex to renew it |

Click an account in the menu to open its desktop app.

## Add an account

1. Click Relaybar, then **Add account**, then **Claude**, **Codex** or **Antigravity**.
2. Type a name (for example *Work*), a short tag (*WK*) and pick a colour.
3. Your browser opens the sign-in page. Sign in.

The account appears in the menu bar a few seconds later. Relaybar also:

- creates its own folder (`~/.claude-work`, `~/.codex-work` or `~/.antigravity-work`), so it never mixes with your other accounts;
- makes a desktop app, such as **Claude Work**, with your tag and colour on the icon (you can turn this off);
- adds Claude and Codex accounts to [T3 Code](https://t3.codes), if T3 Code is installed.

<img src="docs/desktop-apps.jpg" alt="Desktop app icons for four accounts, each in its own colour with its tag" width="900">

In T3 Code, every account shows up in the model picker with its own tag, ready to choose per chat.

<img src="docs/t3-code.jpg" alt="T3 Code's model picker listing the new Studio account next to the other accounts, each with its tag" width="700">

## Remove an account

Click Relaybar, then **Customize**, the account, then **Remove**. You can hide it, or delete it from your Mac: its folder, desktop app, saved login and T3 Code entry. Deleting asks three times, and files go to the Trash. Your main `~/.claude`, `~/.codex` and `~/.gemini` folders can only be hidden.

## Combine accounts

Optional. T3 Code uses whichever of your accounts has room. When one runs out, the next one takes over, so you stop switching by hand.

> **Combining accounts can get your accounts banned.** Anthropic, OpenAI or Google may treat it as against their terms, and Google can disable Antigravity or account services for proxy use. Relaybar cannot stop or undo a ban. Two rules:
> 1. Use your plans only for your own work. Never use them to serve other people.
> 2. Use Claude plans only for Claude models in Claude Code. Never use them in any other app.
>
> Run the helper only on your own computers at home. Never on a cloud server or behind a VPN.

1. Click Relaybar, then **Combine accounts…**.
2. Check **Runs on**. Relaybar fills in the best computer: a Linux computer at home that is always on, or this Mac.
3. Tick the box to accept the risk, then click **Combine**.
4. Click **Sign In** on each account and sign in to that account in the browser. Relaybar checks it is the right account. **Done** works once one account is signed in. Accounts left out show in **All accounts** with "Not signed in".

New chats in T3 Code now use **Claude+**. **Codex+** and **Antigravity+** are there too. Your single-account entries stay. In a terminal, use `claude+`, `codex+` and `agy+`. They use your normal `~/.claude`, `~/.codex` and `~/.gemini` folders, so your own rules, skills and settings apply, and Relaybar edits nothing in them. Codex and Antigravity get the combined accounts through settings given at launch. `agy+` and Antigravity+ offer only the models of your Antigravity accounts, so your Claude and ChatGPT plans never run inside Antigravity.

How it works:

- **The helper:** [CLIProxyAPI](https://github.com/router-for-me/CLIProxyAPI) picks the account. Relaybar installs it, checks the download, and locks it in: it cannot read your home folder or Keychain, or start other programs. It listens only on the computer that runs it.
- **Your logins:** you sign each account in to the helper again. The helper keeps those new logins on the computer that runs it and renews them. Your normal logins stay as they are.
- **Where it runs:** this Mac, or a Linux computer at home. Other computers reach it with SSH, by its home network address, its Tailscale address or its SSH name. If SSH asks for a password, **Set Up SSH for Me** makes a key and opens Terminal so you type that computer's password once.
- **Away from home:** this needs [Tailscale](https://tailscale.com). If both computers already have it, Relaybar uses it by itself. If not, **Set Up Tailscale…** does the steps. You type your Mac password, click Allow once and sign in once.
- **Order:** automatic by default. New chats use the account whose weekly limit resets soonest, as long as it has at least 10% left in both its 5-hour and weekly limits. That way each account is used before it resets. An account under 10% moves down until it recovers. Open chats stay on their account, so their prompt cache is not rewritten. To pick the order yourself, open **All accounts**, then **Change order…**, and choose **Use my order**. Then each account is used until it runs out, and the next one takes over only then. Only the Mac that set up the helper changes the order; other Macs show it.
- **Pause:** in **All accounts**, untick an account to pause it. Tick it to use it again.
- **Sign in again:** in **All accounts**, open **Sign in again** and pick an account to refresh its helper login in place without losing its order or paused state. Cancel keeps the current login.
- **Other Macs:** Relaybar finds a home computer that already runs the helper and offers **Use combined accounts**.
- **Computers window:** in **All accounts**, click **Computers…**. The computer that runs the helper sits in a cloud in the middle with your account counts. Each added computer is a card around it. Cyan dots mean Tailscale and grey dashes mean the home network. Click or right-click a card or the cloud to add an account, link, move, order or remove.
- **Linux computers:** in the **Computers** window, click the **Add a computer…** tile (it shows only when the helper runs on another computer) and pick one. Relaybar gives it its own SSH key that the home computer accepts only for the helper, and, if that computer already has a Claude Code or Codex login or setup, asks once whether to **Replace** those logins with your combined accounts or **Keep Them**. Replace makes plain `claude` and `codex` use the combined accounts; Relaybar keeps the old logins and settings aside and puts them back on Remove. If you changed those files after that, Remove takes out only Relaybar's lines and keeps your changes. Keep Them adds `claude+`, `codex+` and `agy+` and, if T3 Code is there, its three entries. Replace also adds `agy+` and the Antigravity+ entry, because plain `agy` cannot use the combined accounts. Relaybar installs Claude Code, Codex and the Antigravity CLI when they are missing, and Remove takes away what it installed. If a linked computer's T3 Code session expires, Relaybar alerts you with a **Re-link** note and a **Re-link T3 Code** menu item so you can pair it again without removing the computer. Right-click its card in **Computers** and click **Remove**; it asks twice. If the computer is off, Remove and Stop offer **Forget It…**, which leaves its files there and removes its key from the home computer when it can.
- **Updates:** each night, the computer that runs the helper installs a new helper version by itself. It waits until a version is 3 days old, checks the download, tests it, and goes back to the old version if the test fails. Relaybar keeps a [block list](pool/blocked-versions.txt) of bad versions.
- **Move the helper:** in **Computers**, right-click the cloud, click **Move the helper…**, pick the new computer and click **Move**. Relaybar sets the helper up there with the same keys, switches this Mac to it, and removes the helper and its logins from the old computer. You sign each account in again, because logins are never copied. Paused accounts and the order stay. Added computers point at the new one by themselves. T3 Code, `claude+` and `codex+` need no change. A computer that already runs a helper, or is in **Computers**, is refused. Moving to this Mac always asks first: other Macs and computers that use your accounts stop working, because a helper on this Mac cannot be reached from them. Relaybar removes the added computers first. If the old computer is off, **Move Anyway** moves, and Relaybar cleans the old computer when it is back. Another Mac that joined shows **Your accounts moved to** the new computer and connects in one click (not after a move to this Mac), and then points the computers it added at the new one.
- **Stop:** **All accounts**, then **Stop combining…**. It asks twice, then removes everything it added.

If a bad helper version is ever reported, click **Stop combining…**, then sign out of all sessions on claude.ai and chatgpt.com. That makes the helper's logins useless.

Stuck, or want to do it by hand? Give your coding agent the [agent guide](docs/combine-accounts-agent.md).

## How live is it?

- **Codex:** updates the moment you send a message, from Codex's own session logs.
- **Claude & Antigravity:** checks when that account is in use (at most once a minute) and every five minutes otherwise. Antigravity shows Gemini 5-hour and weekly limits in the menu bar and all returned model pools (Gemini and Claude/GPT, plus any extra buckets such as Argon when present) in the dropdown card.
- **Logins:** Relaybar only reads them and never renews them, because renewing would sign the account out of Claude Code. When you combine accounts, you sign each account in to CLIProxyAPI again. CLIProxyAPI keeps those new logins on the computer that runs it and renews them. Relaybar itself still never copies or renews a login.

## Updates

Relaybar updates itself. It checks for a new version every hour and installs it the next time it starts. **Check for updates…** in the menu checks now.

## Privacy

- No analytics and no server of its own. Relaybar asks Anthropic and OpenAI for your usage with your own logins.
- Crash reports. If Relaybar crashes, it sends a report to [Sentry](https://sentry.io) in the EU so the crash can be fixed. A report holds the Relaybar version, the macOS version, the chip type (Apple or Intel) and where in the code it crashed. Before it leaves your Mac, Relaybar removes emails, your name, your computer's name, other computers' names and folder paths, and Sentry drops your IP address and location. To stop it, untick **Send crash reports** in the Relaybar menu.
- Logins stay in your Keychain and in Claude's and Codex's own files. Relaybar never copies them.
- When you combine accounts, Relaybar asks ipinfo.io for each computer's public address to check it is at home. Each night, the computer that runs the helper asks GitHub for new helper versions and Relaybar's block list. The helper itself also checks some tool versions online when it starts.
- Desktop apps are clones of the official Claude and Codex apps on your disk. A clone takes almost no extra space.

## Requirements

- macOS 14 or later, on Apple silicon or Intel.
- [Claude Code](https://claude.com/claude-code) or the [Codex CLI](https://github.com/openai/codex), to sign in new accounts.
- The Claude or Codex desktop app, for per-account desktop apps.

## Build from source

```bash
git clone https://github.com/sgaabdu4/relaybar.git
cd relaybar
./build.sh --install
```

`scripts/test.sh` runs the tests. `scripts/efficiency.sh` launches the built app and fails if it uses more than 30 MB of memory or more than 1% CPU while idle. Every merge to `main` that changes the app publishes the next version (1.0.1, 1.0.2 and so on), signed and notarised.

## Credits

- Claude, Codex and Antigravity logos from [OpenUsage](https://github.com/robinebers/openusage) by Robin Ebers, MIT licence (`Resources/LOGOS-LICENSE.txt`).
- Claude is a trademark of Anthropic. Codex, ChatGPT and OpenAI are trademarks of OpenAI. Antigravity and Gemini are trademarks of Google. Relaybar is not affiliated with any of them.
- Screenshots use sample accounts.

## Licence

[MIT](LICENSE)
