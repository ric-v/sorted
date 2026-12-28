# Putting Sorted on Google Play

What is ready, what to enter, and what only the owner of the developer account can do.

## Only you can do this

1. Make a developer account at https://play.google.com/console and verify your identity. A new personal account has to run a closed test before the app can go public. The console shows the current rule.
2. Choose an app id of your own, such as `com.yourname.sorted`. It can never change later. Put it in `android/own.properties` with your signing key (see the README). Keep the key safe.
3. Build the file for the store: `flutter build appbundle --release`. It is `build/app/outputs/bundle/release/app-release.aab`.
4. Fill in the listing and the forms below, and send it for review.

## Listing

- **Name:** Sorted: spending from bank SMS
- **Short description:** Finds your payments in bank SMS, sorts them and plans your month. No ads, no account.
- **Full description:**

  > Sorted lists your payments by itself, from the SMS your bank already sends you. Say once what a shop is, and every payment there is sorted.
  >
  > • What is safe to spend today
  > • Bills, subscriptions and monthly limits
  > • Splits: who owes you, and what you owe
  > • Statements of your bank and card, as PDF or Excel
  > • Loans, net worth and a tax estimate for India
  > • Reminders before insurance, warranties and IDs end
  > • Bills, policies and IDs at hand, kept on your phone
  >
  > Your data stays yours. Sorted uploads nothing by itself, and has no account and no ads. Your money is in one file that you can keep in your own Google Drive. Documents stay on your phone unless you switch on a copy of your own.

- **Category:** Finance. **Pictures:** `docs/images`.
- **Privacy policy:** https://github.com/ric-v/sorted/blob/main/docs/privacy.md

## Permissions declaration: SMS

- **Core functionality:** SMS-based money management. Google's policy lists it as an exception, for apps that track and manage a budget: https://support.google.com/googleplay/android-developer/answer/10208820
- **Permissions:** `READ_SMS`, `RECEIVE_SMS`
- **Why:** "Sorted lists a person's payments from the messages their bank sends, to show spending, bills and what is safe to spend. This is the main feature. Only messages from banks and the provident fund (EPFO) are opened, login codes are dropped, and nothing leaves the device: the app only goes online to load public lists of fund values and coin prices, if the person asks for it. The app asks on a screen of its own that says what is read and why, before Android's dialog, and works without it."
- **Video:** record the first setup up to the screen that says how many payments were found.

## Data safety

Data that stays on the device does not count as collected. Answer that no data is collected or shared. The files in Google Drive (`finance.json`, and the documents if that is switched on) go to a place the person chose, through Android's own file screen. Check the console's current wording for this when you fill in the form.

## Financial features

Choose the option for budgeting or expense tracking. Sorted gives no loans and moves no money. "Pay with UPI" only opens another app.

## Already done in the code

- Documents are photographed with the phone's camera app, so there is no camera permission. The fingerprint check is Android's own.
- Targets Android 16 (API 36), which new apps need since 31 August 2026.
- No exact alarms, which Google allows only for alarm clocks and calendars.
- The screen before the SMS permission says what is read, why, and that it also happens while the app is closed.
- Privacy text in the app, under Setup.
