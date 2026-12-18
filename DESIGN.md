---
platform: macOS
toolkit: AppKit
theme: Sources/Relaybar/Theme.swift
library: UI-LIBRARY.md
spacing:
  hairline: 1px
  xxs: 2px
  xs: 4px
  sm: 6px
  bar: 7px
  md: 8px
  toast: 9px
  lg: 10px
  xl: 12px
  card: 14px
  indent: 18px
  panel: 20px
rounded:
  track: 2px
  tag: 4px
  button: 5px
  row: 6px
  box: 8px
  panel: 10px
  toast: 12px
layout:
  content_max: 384px
  list: card
  detail: dialog
  form: above
---

# Relaybar Design

## Overview

A menu bar item plus one dropdown menu, drawn with AppKit. Principles: compact width in the menu bar, colour identifies the account, numbers stay readable in light and dark menu bars, nothing dims to transparency.

## Colors

- Account colours: the AppKit system colours orange, blue, green, purple, pink, teal, yellow and red, plus "No color" (label colour). Owner: `Tint` in `Sources/Relaybar/Render.swift`.
- Low warning (10% left or less): light red, sRGB (1, 0.55, 0.55) in dark appearance and (0.88, 0.3, 0.3) in light. Owner: `Tint.low`.
- Text: `labelColor`, `secondaryLabelColor` and `tertiaryLabelColor`; bar track `quaternaryLabelColor`.
- Combined accounts: system cyan (`#32ade6`, `PoolSetup.combinedColor`) for the "in use" dot and text and for the T3 Code "Claude+" and "Codex+" entries. "paused" uses `tertiaryLabelColor`; "signed out" uses system red.
- Desktop app icons: a tile filled with the account colour (18% lighter at the top, 14% darker at the bottom), a white logo (centred; with a tag it sits above the pill, with a gap, so it never touches the pill; owner `DesktopIconLayout`) and a white pill with the tag in the account colour mixed 45% with black, so the tag reads at 3:1 contrast or better on white. Owner: `DesktopApp.icon`.
- Shared literal theme colours: `Theme.iconPillFill` (desktop app icon pill fill), `Theme.tagCutoutMask` (menu bar tag pill cutout mask), `Theme.primaryButtonFill` (the accent colour mixed 25% with black) and `Theme.primaryButtonText` (white) for the filled button of a confirmation note. Owner: `Theme` in `Sources/Relaybar/Theme.swift`.

## Typography

System font only. Menu bar: monospaced digits 9 pt medium (two stacked numbers) or 12.5 pt medium (one number); tag 6 pt bold rounded. Dropdown: name 13 pt semibold, labels 11 pt, values 12 pt medium monospaced digits. Owners: `Render`, `AccountCard`.

## Layout

- Menu bar: one status item, accounts left to right, 7 pt apart; each account is a 15 pt logo with its tag pill at the bottom left, then the numbers right-aligned.
- Dropdown: cards 250 pt wide with a 14 pt inset; a 22 pt header row (logo and name), then one 18 pt row per limit: label, bar, value, reset time.

## Components

- Atoms: logo (Claude, Codex or Antigravity SVG, tinted), tag pill, bar, value text.
- Molecules: menu bar account group (logo, tag, stacked numbers); limit row (label, bar, value, reset).
- Organisms: `AccountCard` (one account, clickable when it has an app to open; shows `5h`/`7d` for Claude and Codex, and `Gem 5h`, `Gem 7d`, `Argon`, `3p 5h` and `3p 7d` rows when an Antigravity account reports extra quota pools); the status item image (`Render.row`).
- Templates: the dropdown — optional top action banners (moved helper, joined pool offer, or red-subtitled "Re-link T3 Code for <host>" when an added computer's T3 Code link expires), account cards, then "Combine accounts…" or "All accounts ›" (subtitle "On homebox" or "On this Mac"), Customize, Add account, Open at login (enabled automatically on first launch from Applications while respecting opt-out), Check for updates…, Quit. The "All accounts" submenu has Claude, Codex and Antigravity section headers, one tickable row per account (states as a second line), "Add an account…", "Sign in again ›" (provider-grouped submenu of pooled accounts that opens a focused single-account "Sign in again" sheet), "Change order…" (a standard `NSAlert` with an "Automatic" / "Use my order" segmented control; Automatic shows the live order read-only with one secondary line, Use my order shows the drag list), a "Computers" section (one row per added computer, showing a red "T3 Code link expired" subtitle when expired, with "Re-link T3 Code" / "Link T3 Code" and "Remove <host>…"), "Add a computer…", "Move the helper…" (subtitle "Now on <host>") and "Stop combining…".
- Pages: the dropdown, the Computers window (`ComputersWindow`: a fixed-width `NSWindow` with the helper in a cloud outline in the middle, one 172 pt card for each computer in two columns, dotted lines drawn with `CAShapeLayer` that move only while the window is visible and Reduce Motion is off (round dots for Tailscale, dashes for the home network), a legend under the cloud, and a menu that opens on click or right-click of a card, the cloud or the empty space; system colours only, with the combined cyan for Tailscale dots and the in-use dot) and the add, rename, remove and make-desktop-app dialogs (standard `NSAlert`). "Add a computer" adds two tick boxes with a one-line secondary subtitle each (shown only when they apply, on by default) and a small secondary note; its password prompt is an `NSAlert` with a secure field. Its setup window is a checklist (`PoolAddPanel`): a green tick for done steps, a spinner on the current step, dim upcoming steps, and a waiting bar with outlined "Cancel" (plus "Copy Link" for browser sign-in only) and a filled primary "Open Again" on the right. Re-linking a computer's T3 Code session reuses `PoolAddPanel` as a single-step "Re-linking <host>" window.
- Shared UI library index: [UI-LIBRARY.md](UI-LIBRARY.md) tracks the shared component entry (`Sources/Relaybar/AccountCard.swift`) for Hard Eng's UI single-source check.

## Do's and Don'ts

- Do treat the tag as the account's short name (such as WK for Work). It is on the desktop app icon because the Dock and the app switcher show no name there, two accounts of one kind share a logo, and a colour alone is not a safe cue. The tag sits on a white pill because white text on the account colour is below 3:1 contrast. Notes name accounts by kind and tag, such as "Claude WK".
- Do keep each menu bar group as narrow as the numbers allow.
- Do use the account colour for its logo, tag and numbers; use light red only for low limits.
- Do show "…" while waiting for numbers and "Login expired" only for a rejected or expired login.
- Do show a pooled account's state as words on the right of its card header ("in use", "paused", "signed out"); no extra summary cards.
- Do build dialogs from native parts: `NSAlert` with the app icon, equal-width buttons, the default on the right, accessory views stacked with even spacing; destructive actions ask twice with Cancel as the default.
- Do confirm a pause, resume or order change with a short note under the menu bar icon that fades after 2 seconds (cyan dot, outlined dot or cyan check); keep alerts for failures.
- Do confirm combining accounts or moving the helper with the same note, never a blocking alert. When the note has a next step it holds its buttons under the text, aligned to the text edge, with one primary button on the right, filled with the accent colour mixed 25% with black so its white text reads at 4.5:1 or better, ("Open T3 Code", "Set Up Tailscale…", "Re-link") and a quiet text button with no fill on the left, and no tick, because the title already says it worked: "Undo" where the action can be undone, "Not Now" for an offer. The note closes by itself after 10 seconds, or stays until a button is pressed when it makes an offer (including an expired T3 Code link); a later note replaces an open offer (the menu item "Use it away from home…" or "Re-link T3 Code" stays), and "Not Now" brings back the combined note with its own buttons.
- Do show a problem that the user must read (a warning that follows combining or moving) in a standard `NSAlert` with one OK button.
- Don't dim accounts with transparency; dark colours become unreadable.
- Don't show emails or account details in the menu bar or in tooltips.
