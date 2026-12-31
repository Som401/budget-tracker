# Budget tracker

A personal iPhone budget tracker. Everything stays on the phone: no server, no account.

- `BudgetTracker/` is the app, called **Budget** on the phone.
- `NotifTest/` is the small app that proved Revolut notifications can be captured. Budget uses its reading rules.

## What Budget does today

- **Month:** spending by category with amounts and percentages, income, money saved, and a comparison with the month before.
- **Activity:** every payment, with search and filters.
- **Manual entry:** in euros. Only your share counts when a payment is shared.
- **Revolut capture:** a Shortcuts automation (iOS 27 or later) passes each notification to the app.
  Payments in another currency count with the euro amount that Revolut shows.
- **Review:** questions the app can't settle by itself, such as an unknown shop or a possible duplicate.
- **Backup:** a file in a folder you choose, and a restore button.
- **Statement import:** CSV exports from Revolut and SG, with a check before saving, no duplicates, and an undo. PDF is not supported yet, and the SG layout has not been tried with a real file.

## Install

1. Open `BudgetTracker/BudgetTracker.xcodeproj` in Xcode.
2. Select the BudgetTracker target, then **Signing & Capabilities**, and choose your personal team.
3. Plug in the iPhone, select it at the top, and press Run.

With a free Apple account the app stops opening after 7 days. Run it again from Xcode. Never delete the app
first and never change its bundle identifier, because both start it empty. Choose a backup folder in Settings.

## Connect Revolut

In Shortcuts, open the Revolut notification automation and add the action **Add Revolut Notification**.
In its "whole notification" field, insert the **Notification** variable. The Notif Test action can stay in the
same automation. Allow it to run when the phone is locked, if that is offered.

Pressing play in Shortcuts passes no notification, so test with a real one.

Balances and security codes are masked before anything is saved.

## Checks

GitHub Actions checks the logic, builds the app and takes screenshots with invented data. Never commit real
statements, names or balances: this repository is public.
