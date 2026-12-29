# Disgelo

[Italiano](LEGGIMI.md)

A Mac app that takes the **iPhone 5s** (GSM and Global) back to **iOS 7.0.6**, with a working passcode and Touch ID, an optional Cydia jailbreak, and starts it up after every restart.

Free and unofficial. Not affiliated with Apple. Use it at your own risk.

Disgelo drives the whole SEP bridge unlock itself, from inside a tethered downgrade — restore, jailbreak and startup in one app, one click.

## Before you start

- **It erases the whole iPhone.** Backups from newer iOS versions can't be restored to iOS 7.
- **It's a tethered downgrade.** If the iPhone shuts down or runs out of battery, it stays in Recovery until you start it with the Mac and Disgelo.
- **Don't use it as your main phone.** iOS 7 gets no security updates and many apps no longer work.
- You can go back to iOS 12.5.8 with Finder, as long as Apple signs it.

## Language

Italian if your Mac is in Italian, otherwise English. To change it for Disgelo only: System Settings → General → Language & Region → Applications.

## What you need

- iPhone 5s Global, `iPhone6,2`: A1457, A1518, A1528 or A1530.
- iPhone 5s GSM, `iPhone6,1`: A1453 or A1533 — **supported, but not yet tested on a real device** (the Global one is).
- A Mac with macOS 11 Big Sur or later — Apple silicon or Intel. On Apple silicon it also needs Rosetta (the app helps you install it).
- A USB cable, internet and about 21 GB of free space.
- The iPhone **activated and jailbroken**, just once, to copy its activation data.

## How to do it

1. On the iPhone, turn off Find My iPhone and sign out of iCloud.
2. Jailbreak it and install OpenSSH. With checkra1n you don't need OpenSSH. Guide: <https://ios.cfw.guide>
3. Open Disgelo, connect the iPhone and press **Get started**.
4. Press **Copy…** for the activation data and **Download** for the iOS files, which come from Apple.
5. Press **Prepare**: a few minutes, and the iPhone isn't touched.
6. If you want Cydia too, leave **Install the jailbreak (Cydia)** checked.
7. Confirm the erase and follow the DFU guide. The restore takes about 10 minutes.
8. Press **Start iOS 7.0.6**.

## If something goes wrong

- **It goes back to Recovery during the unlock:** quit Spotify in every account on the Mac, switch port or cable and try again.
- **DFU mode doesn't start:** common the first few times. Let go of the buttons and try again.
- **The restore is interrupted:** the iPhone isn't damaged. Put it back in DFU mode and try again.
- **Asking for help:** open *Log* and press *Copy*. The copy hides your iPhone's identifiers; the file `~/Library/Logs/Disgelo.log` doesn't.

## Your data

It stays on your Mac, in `~/Library/Application Support/Disgelo`. The `dispositivi` folder holds your iPhone's activation data: **back it up and don't publish it**.

## For developers

- `./compila.sh [destination]` builds the app; the Command Line Tools are enough.
- `Sources/Telefono.swift`: usbmuxd, lockdown and SSH over the cable. `Motore.swift`: detection and startup. `Downgrade.swift`: preparation and restore. `Vista.swift`, `Neve.swift`: interface. `Lingua.swift`: English translation.
- `Script/prepara.sh`: prepares the signature, boot files and IPSW; it doesn't touch the iPhone.
- `prove/`: tests with a fake iPhone (`-D PROVA`, needs paramiko).
- `Disgelo --demo` shows the app without an iPhone.

Based on the work of pwnerblu and on Dethrider's SEP bridge. Full credits and licenses in `LICENZE.md`.
