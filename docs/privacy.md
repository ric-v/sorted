# Privacy policy of Sorted

Last changed: 27 December 2026

Sorted finds your payments, sorts them, and keeps them in one file that you own. It has no account, no ads and no tracking. It uploads nothing. It goes online for one thing only, and only if you ask for it: the public list of fund values, described below.

## What the app reads

- **Bank SMS (Android, only after you turn it on).** The app looks at who sent a message, and opens only messages from the senders of banks and card issuers. It reads those of the last 90 days once (up to 120 days when your statements are older), and new ones as they arrive, also while the app is closed. It uses them to list your payments, bills and balances. Messages with login codes are dropped. When a sender's name looks like a bank that the app does not know, the app keeps that name and the number of its messages, and asks you whether it is your bank. It opens those messages only after you say so.
- **Alerts of apps (Android, only after you allow notification access).** Only alerts of the apps you switch on in Setup are read. All others are ignored.
- **Statements of banks, cards and investments that you choose.** They are read on your device. The files and their passwords are not kept.
- **The names of the apps on your phone (Android).** They are used to suggest your bank and UPI apps. They are not saved, except for those you switch on.
- **Receipt photos that you add (Android).** They stay on the phone.

## What the app keeps

Payments, bills, balances, limits and plans, with the text of the bank message behind a payment. They are kept in the app's own storage on your device, and in `finance.json`.

## Where your data goes

Nowhere, unless you send it. When you choose a place for `finance.json`, such as your own Google Drive, the app of that service uploads the file under its own terms. When you ask someone for their share of a bill, the message goes to the app you pick. The makers of Sorted receive nothing and cannot see your data.

## Fund values from the internet (optional, off at first)

When you tap "Get fund values" or switch on the daily update, the app loads the day's price list from the Association of Mutual Funds in India (portal.amfiindia.com). The list is the same for everyone. Your funds are looked up in it on your device. The request has no name, account or list of funds in it. As with any website, AMFI's server can see the internet address that the request comes from.

## Permissions

| Permission | Why |
| --- | --- |
| Read and receive SMS | To list payments from bank messages. Optional. |
| Notification access | To list payments from bank and UPI apps. Optional. |
| Notifications | For reminders and questions about a payment. Optional. |
| Internet | Only for the list of fund values, when you ask for it. |
| Start after a restart, network state | To set reminders again, and to save your file when you are online. |

You can take each permission back in Android's settings at any time.

## Deleting your data

Uninstall the app to delete all it keeps on your device. Delete `finance.json` where you saved it. There is nothing else to delete, because nobody else has a copy.

## Children

Sorted is not made for children.

## Contact

Open an issue at https://github.com/ric-v/sorted/issues. Do not post bank messages or other personal details there.
