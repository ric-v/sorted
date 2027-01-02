# Privacy policy of Sorted

Last changed: 2 January 2027

Sorted finds your payments, sorts them, and keeps them in one file that you own. It also reminds you of things that end, and keeps your documents on your device. It has no account, no ads and no tracking. It uploads nothing by itself. It goes online for prices only, and only if you ask for them: two public lists, described below.

## Why Sorted is local-only

Financial messages and documents are deeply personal. You should not have to hand your bank SMS, spending history, statements, or IDs to someone else's server just to track your money.

- **No Sorted servers or accounts.** There is no sign-in, no cloud database, and no way for the makers of Sorted to see your data.
- **Processed on your device.** Bank SMS, app alerts, PDF statements, and documents are read directly on your phone.
- **Never leaves your own account.** Your backups (`finance.json`, and optionally `sorted-documents.zip`) are written only to a place you choose — such as your own Google Drive — using your device's file picker. Nothing is sent outside your own device or account, unless you share home costs with another person, described below.
- **Public price lookups only (optional).** If you turn on fund or coin prices, the app downloads the same public price list everyone gets and looks up your holdings locally, without sending what you own.

## What the app reads

- **Bank SMS (Android, only after you turn it on).** The app looks at who sent a message, and opens only messages from the senders of banks and card issuers, and those of the provident fund (EPFO). Of EPFO's messages it keeps only the balance, its date and the last digits of the member number. It reads those of the last 90 days once (up to 120 days when your statements are older), and new ones as they arrive, also while the app is closed. It uses them to list your payments, bills and balances. Messages with login codes are dropped. When a sender's name looks like a bank that the app does not know, the app keeps that name and the number of its messages, and asks you whether it is your bank. It opens those messages only after you say so.
- **Alerts of apps (Android, only after you allow notification access).** Only alerts of the apps you switch on in Setup are read. All others are ignored. If you switch on your mail app, the alerts it shows of your bank's emails are read like the bank's own. An email that tells of no payment, bill or balance is not kept, and the mailbox itself is never opened.
- **Files that you share to Sorted (Android)**, such as a statement, a bill or a screenshot of a payment. They are read on your device, and nothing is added until you say so.
- **Statements of banks, cards and investments that you choose.** They are read on your device. The files and their passwords are not kept.
- **The names of the apps on your phone (Android).** They are used to suggest your bank and UPI apps. They are not saved, except for those you switch on.
- **Receipt photos that you add (Android).** They stay on the phone.
- **Documents that you photograph or choose**, such as bills, policies and IDs. They are read on your device to find the dates, the price and the number. Photos are taken by your phone's own camera app and handed to Sorted. They are not put in your gallery.

## What the app keeps

Payments, bills, balances, limits and plans, with the text of the bank message behind a payment. They are kept in the app's own storage on your device, and in `finance.json`. So are your renewals: their name, end date, price and reminders. And so is what you enter about a car or bike: its name, fuel, the day it was registered, kilometres, services and the phone number of your insurer. The number plate is not asked for. It is only kept if you save a photo of the RC, with your documents on the device.

Documents, their numbers and the passwords of PDF files are kept only in the app's own storage, not in `finance.json`. On Android, IDs show only after you unlock them with your fingerprint, face or screen lock. The lock hides them in the app. It is not an extra encryption on top of the one your phone has.

The app also keeps the balances that your bank states in its messages, to notice when a payment is missing. They are in the app's own storage only.

**Widgets and the notification that stays (Android, optional).** They show what is safe to spend, what you spent, the next bills and renewals, and how many payments wait for you. Anyone who sees your home screen can read them, so Setup has a switch that hides the amounts on widgets, and another for notifications. On a locked phone that hides private notifications, the one that stays shows no amounts. What you type into it is saved like any payment.

**The app lock (Android, optional).** Sorted can ask for your fingerprint, face or screen lock before it opens. Like the lock for IDs, it hides what is in the app and is not an extra encryption.

## Where your data goes

Nowhere, unless you send it. When you choose a place for `finance.json`, such as your own Google Drive, the app of that service uploads the file under its own terms. When you ask someone for their share of a bill, the message goes to the app you pick. When you share a document, it goes to the app you pick. The makers of Sorted receive nothing and cannot see your data.

**A copy of your documents (Android, optional, off at first).** When you switch it on, you choose a place, such as your own Google Drive. The app writes all documents there as one file, `sorted-documents.zip`, and again after each change. It has your IDs and their numbers in it, without a lock, so anyone who can open that place can open them. Passwords of PDF files are left out. Switching it off leaves the last file where it is until you delete it.

**A backup with a password (optional, off at first).** It is one file, `sorted-backup.sorted`, in a place you choose. It holds everything in the app, including your documents, and is encrypted with your password. Passwords of PDF files are left out, and so is the key of a home for two: on a new phone you join it again with a new code. The app keeps a key made from the password in its own storage, for the weekly backup, and never the password itself. Without the password nobody can open the file, and neither can you: it cannot be recovered.

**A home for two (optional, off at first).** You and one other person can share the costs of your home. Each of you keeps your own Sorted, and only these costs meet in one file, `our-home.sorted`. Of each payment that goes there it holds the name of the shop or person paid, the day, the amount, the category and who it was for. It also holds the two names you give yourselves, the money you sent each other for the home, and the limits and bills of the home. It never holds your bank, your notes, balances, salary, documents, or that other payments exist. You choose which categories go there, and can keep any payment private.

The file is either in a place you choose, such as your own Google Drive, where you share it with the other person yourself, or you two send it to each other. It is encrypted with a code of 12 letters and digits that Sorted makes, so the service that stores it cannot read it. Anyone with both the file and the code can. Each phone keeps the key in the app's own storage, never in `finance.json`. When you make a payment private or leave the home, Sorted takes it out of the file, and out of the other phone the next time Sorted updates there. It cannot take back what the other person has written down, photographed or exported, or earlier versions that the storage service keeps.

**Reporting a wrong reading (optional).** Sorted can prepare a report for its public page on GitHub. It covers names, numbers and amounts in the bank's message, and shows you the text before anything leaves the app. Your browser then opens GitHub with that text, and you decide whether to post it. Anyone can read what is posted there, under your GitHub name.

## Prices from the internet (optional, off at first)

When you tap a button for it or switch on the daily update, the app loads the day's list of fund values from the Association of Mutual Funds in India (portal.amfiindia.com). It also works out the price of gold and silver from it.

Crypto prices are separate. When you turn them on, or tap "Get the price from CoinDCX", the app loads the list of all coin prices from CoinDCX (api.coindcx.com).

Both lists are the same for everyone. What you own is looked up in them on your device. The requests have no name, account or list of what you own in them. As with any website, the server can see the internet address that the request comes from.

## Permissions

| Permission | Why |
| --- | --- |
| Read and receive SMS | To list payments from bank messages. Optional. |
| Notification access | To list payments from bank and UPI apps. Optional. |
| Notifications | For reminders and questions about a payment. Optional. |
| Fingerprint, face or screen lock | To show your IDs, and to open the app if you lock it. Android does the check. Sorted only hears yes or no. |
| Internet | Only for the lists of fund values and coin prices, when you ask for them. |
| Start after a restart, network state | To set reminders again, and to save your file when you are online. |

You can take each permission back in Android's settings at any time.

## Deleting your data

Uninstall the app to delete all it keeps on your device. Delete `finance.json`, `sorted-documents.zip` and `sorted-backup.sorted` where you saved them. Nobody else has a copy. If you share a home, leave it first, so that your payments go from `our-home.sorted` and from the other phone.

## Children

Sorted is not made for children.

## Contact

Open an issue at https://github.com/ric-v/sorted/issues. Do not post bank messages, documents or other personal details there. For a message that was read wrongly, use the report in the app, which covers them.
