# Budget tracker

A personal iPhone budget tracker. For now this holds only **Notif Test**, a small app that checks
whether bank notifications can be captured through Apple's Shortcuts app.

An iPhone app can't read another app's notifications. Instead, a Shortcuts automation (iOS 27 or later)
passes the text to the "Save Bank Notification" action of this app. Everything stays on the phone.

## Install

1. Open `NotifTest/NotifTest.xcodeproj` in Xcode.
2. Select the NotifTest target, then **Signing & Capabilities**, and choose your personal team.
3. Plug in the iPhone, select it at the top, and press Run.

With a free Apple account the app stops opening after 7 days. Run it again from Xcode without deleting it.

## Set up the shortcut

1. In Shortcuts, create a shortcut and choose **Automation**, then **Notification**.
2. Choose Revolut as the app and leave the filters empty.
3. Add the action **Save Bank Notification**. It has two fields, "choose title" and "choose message".
   In each one, insert the **Notification** variable, then tap it and pick **Title** or **Body**.
4. Turn the automation on. If it is offered, allow it to run when the phone is locked.

Pressing play in Shortcuts passes no notification, so test with a real one.

Balances and security codes are masked before anything is saved.
