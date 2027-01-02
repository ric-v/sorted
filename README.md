# Sorted

An app that keeps life sorted: your money, what has to be renewed, and your documents. Money is in one file you own, `finance.json`. It runs on Android, iPhone, Windows, Mac, Linux and in a browser. On Android it also fills itself: it reads payment notifications and bank SMS on the phone and sorts them into categories. Everywhere it reads your bank and credit card statements.

<p><img src="docs/images/today.png" width="32%" alt="Today, with what needs you and what ends in the next 90 days"> <img src="docs/images/renewals.png" width="32%" alt="Renewals and what they cost in a year"> <img src="docs/images/documents.png" width="32%" alt="Documents, with IDs locked"></p>
<p><img src="docs/images/home.png" width="24%" alt="Money, with the money left this month"> <img src="docs/images/review.png" width="24%" alt="Review, one payment at a time"> <img src="docs/images/plan.png" width="24%" alt="Plan overview"> <img src="docs/images/budget.png" width="24%" alt="Budget by category"></p>
<p><img src="docs/images/wide.png" width="98%" alt="Today on a computer"></p>

The pictures show made-up data.

## On each platform

| | Finds payments by itself | Where finance.json is |
| --- | --- | --- |
| Android 8 and later | Yes, from notifications and SMS | A file you choose, such as one in Google Drive |
| Windows, Mac, Linux | No | A file you choose, such as one in a folder that Drive keeps in sync |
| iPhone, iPad | No, iOS does not let apps read alerts | In the app. Import and export it by hand |
| Browser | No | In the browser. Import and export it by hand |

The app speaks English and Hindi. Everything else works everywhere: search, tagging, review, budgets and plans. When two devices use the same file, each change is merged and the newer one wins.

## What it does

- **Today**: what needs you, what ends in the next 90 days, and what is safe to spend.
- **Renewals**: insurance, PUC, warranties, rent agreements, subscriptions, passports. It reminds you before each ends and adds up what they cost in a year.
- **Your car or bike**: what it costs in a year and for a kilometre, from the payments that are here already. After a payment for fuel, Android asks in the notification what the meter says, and the app works out how far a litre takes you, from one full tank to the next. It tells you when the next service is due, by date or by kilometres, how long your next PUC lasts under the rules of November 2026, and what is left to do with the bank once the loan is paid. A page with the emergency numbers and what to do after an accident works without internet. The app reads the meter, a service bill and the RC from a photo, on the phone itself.
- **Documents**: photograph a bill, a policy or an ID. On Android the app reads the dates, the price and the number on the phone itself, shows you what it found, and sets the reminder. IDs open with your fingerprint or screen lock, and their number can be covered before you share them. Documents stay on the device. On Android you can switch on a copy in a place of yours, such as Google Drive. The browser version has no documents.
- **Money, Renewals, Vehicle and Documents can each be switched off** at the top of Setup. That hides them and deletes nothing.

- **Captures payments** from the apps you switch on, and from bank SMS if you allow it. The same payment told by two apps is counted once.
- **Finds missing payments** (Android): banks may stop sending SMS for small payments. When the balance in one alert does not fit the balance in the one before, the app shows how much is missing, between which two alerts, and lets you add it or ignore it.
- **Shows what each bank tells you** (Android): Setup lists, for each of your banks, whether its SMS, app alerts and emails reach the app, and how to switch the missing ones on. Emails are read from the alert your mail app shows, never from the mailbox.
- **Quick to add by hand**: type "250 lunch" or "250 lunch yesterday". On Android widgets, the notification that stays and a button in Quick Settings open that line.
- **At hand** (Android): five widgets (today, safe to spend, coming up, this month, quick buttons), and a quiet notification that stays. It shows what is safe to spend and has up to three buttons, and you can type a payment into it. Android 14 and later let you swipe it away. Setup says whether it then comes back at once or in the morning.
- **Lock and backup**: on Android the app can ask for your fingerprint or screen lock. A backup of everything, documents included, goes to one file with a password, by hand or once a week.
- **Takes what you share** (Android): share a statement, a bill or a screenshot of a UPI payment to Sorted. It shows what it read and adds nothing until you say so.
- **Leaves out money you move between your own accounts.** It is neither spending nor income. The app recognises both sides by the bank's reference or by your own name, and asks when it is only likely. You can switch it on or off for any payment.
- **Any month or day**: tap the month above the ring in Money.
- **Splits**: what others owe you and what you owe. Ask for a share with a message that has your UPI ID, or pay yours with your UPI app.
- **Pay with UPI** (Android): opens the UPI app you choose, and shows the payment here once the bank's alert arrives. UPI does not let other apps start a payment to a person, so you enter the amount there.
- **Your own categories**: make new ones and change the name, icon and colour of any. Hide what you never use, or remove one of yours and move its payments. In `finance.json` a renamed category keeps its first name; what you changed is in `settings`, under `cat:` and that name. Files made before 0.17 have three wide categories, such as "Fuel and car". They keep them, and the app shows each payment in its part: Fuel or Car.
- **Shows your money on one page:** the balance of each bank account, which you can correct, and what each card is due and when.
- **Reads statements** of bank accounts and credit cards, as PDF or Excel (with a password too) or CSV. On Android it also reads scans and photos, on the phone itself. It checks the payments against the balances or totals on the statement, shows you what it read before it adds anything, and does not add a payment twice. You can choose several files at once, from different banks. If the app does not understand a table, you say which column is which, and it remembers that for the next file. The browser version reads Excel and CSV only.
- **Asks for a tag** when it does not know a payment, and passes the tag on to payments that look alike.
- **Reads investments**: the consolidated account statement (CAS) of CDSL, NSDL, CAMS or KFintech as PDF, and the holdings, P&L and capital gains reports of Indian brokers as Excel or CSV. Columns are found by their headings and checked against the totals in the report. What stands in several reports counts once. It also reads EPF passbooks, NPS statements, the AIS, crypto reports and reports in dollars. PPF and Sukanya statements count as savings, not spending.
- **Everything else you own**: PPF, EPF, EPS, NPS, deposits, insurance, gold and silver by weight, crypto, property, vehicles and other things. Savings grow by their interest, and payments into PPF, Sukanya and NPS are added. The EPF balance comes from EPFO's SMS. If you ask for it, the app gets the newest prices of funds, gold, silver and coins.
- **Looks ahead to payday**: starts from each bank balance and takes off the bills, card bills, EMIs and usual daily spending it knows about. It warns two days before an account runs short and says which other account can spare the money. It never moves any.
- **A home for two**: you and one other person each keep your own Sorted, and only home costs meet in one locked file, in Google Drive or sent by hand. It shows who paid what, who owes whom, a budget and bills for both. Only your own part counts in your spending. Everything else stays on your phone, and the other phone is not told that it exists.
- **Goals**: an emergency fund, a trip, a loan that ends early. Each has the month in which it is done, and its share is one of your payday steps. "The next ₹10,000" shows what the money would do in the fund, the loan and investing. It promises no returns.
- **Answers in search**: "petrol since june", "groceries october and november", "when did i last pay the electrician", "biggest in december", "enough for 5000 on friday". It is worked out on the device, without an AI model, and the questions are in English.
- **Tax for the year**: what comes off your salary, what is left to pay yourself and by when, and whether the old or the new regime costs less. It compares what you have with the tax department's list (the AIS), and makes a tax pack for you or your accountant as PDF and Excel. For the old regime it makes rent receipts and one file with all proofs. Files are read on your device. Your PAN, your landlord's PAN and the files never go into `finance.json`, and Sorted does not file or pay anything.
- **Plans**: safe to spend today, budget, payday steps, loans, investments and net worth, subscriptions, weekly summary, shared costs, F&O results and an Indian tax estimate. You can type in your take-home pay, limits, loans, what you own and your yearly salary.
- **Dark or light**, as your phone is set. Setup also lets you keep it always dark or always light.
- **Reminds** you of bills, budgets that are nearly used, and loose ends at the end of the day.

It is written for people in India: amounts in rupees, and Indian tax rules. It knows about 65 banks and cards and the 28 regional rural banks by name. When another sender looks like a bank, the app asks you once whether it is yours. Accounts and cards at the same bank are kept apart by their last digits. The list is in `lib/core/banks.dart`, one line for each. It reads alerts in English, Hindi and nine other Indian languages, and card payments in other currencies. Banks word their alerts in many ways and change them. If yours is read wrongly, open the payment and tap "Is something read wrong?". The app covers the names, numbers and amounts and opens the report for you to check and post.

## Add a language

The code is written in English. `lib/lang/hi.dart` has the Hindi text for each English one. Copy it for another language, translate the right side, and add a line in `lib/say.dart`. A text that is missing shows in English. A script the app's font does not have needs a font in `pubspec.yaml` and in `lib/look.dart`.

The Hindi was written by an AI and needs a check by someone who speaks it. Corrections are welcome.

## Privacy

The full text is in [docs/privacy.md](docs/privacy.md). What Google Play needs is in [docs/play-store.md](docs/play-store.md).


- The app uploads nothing by itself. It writes to the files you picked, and Drive or another app does the syncing. It can load two public lists from the internet: AMFI's fund values, which also tell the price of gold and silver, and CoinDCX's coin prices. Each is loaded only when you tap a button for it or switch on the daily update, and coin prices have a switch of their own. The lists are the same for everyone and are looked up on the device, so nobody learns what you hold. The code is `lib/device/fetch_io.dart`.
- Login codes are dropped before anything is stored. Only their count is kept.
- On Android, SMS reading is off until you switch it on. Only messages from banks and the provident fund (EPFO) are opened.
- Statements are read on the device. The file and its password are not kept.
- Long numbers in alert and statement texts are masked.
- `finance.json` holds your finances and the dates of your renewals in plain text, so keep it in a private folder.
- Documents and their numbers are never in `finance.json`. The optional copy, `sorted-documents.zip`, has them without a lock. The backup, `sorted-backup.sorted`, is encrypted with your password (scrypt, AES-256, HMAC-SHA-256; `lib/core/locked.dart`). So is `our-home.sorted`, with the code of the home. What goes into it is in `lib/core/home_file.dart` and `send` in `lib/core/home_sums.dart`.

## Build

Install [Flutter](https://docs.flutter.dev/get-started/install) 3.50.4, then:

```sh
flutter run                                       # on this computer or a connected phone
flutter build apk --release                       # also: linux, windows, macos, ios
flutter build web --release --no-web-resources-cdn
```

Windows, Mac and iPhone versions have to be built on Windows and on a Mac. GitHub builds all of them after every push: open a run under Actions and look under Artifacts. The iPhone build is not signed, so it needs your own Apple team in Xcode before it can go on a phone.

### Your own Android key

Android updates an installed app only when the id and the signing key stay the same and the number after `+` in `pubspec.yaml` goes up. Make a key once, and keep it safe and outside the repository:

```sh
keytool -genkeypair -keystore ~/sorted.p12 -storetype PKCS12 -alias app -keyalg RSA -keysize 3072 -validity 10000 -dname CN=Sorted
```

Then put this in `android/own.properties`, which git ignores:

```properties
package=com.example.sorted
storeFile=/home/me/sorted.p12
passwordFile=/home/me/sorted.pass
keyAlias=app
```

## Set up

1. Open the app and tap **Get started**. It asks one question at a time: your banks, bank SMS, what the most common shops are, your take-home pay, and a plan made from your own payments. Every question can be skipped.
2. Not sure yet? Tap **Look around with sample data**. Nothing in it is kept.
3. If you already use Sorted on another device, tap **I already use Sorted** and open your `finance.json`.
4. Tap **Set up Google Drive** in Setup to keep `finance.json` in your own Drive, as a backup and for your other devices. The app shows the steps for each kind of device. Sorted itself never signs in to Google.
5. Add your bank and card statements in Setup, now or later. Tested are made-up statements in the PDF layouts of SBI, HDFC, ICICI, Axis, Kotak and Yes Bank, and of HDFC, IDFC, ICICI and SBI cards. Others often work too: the check screen shows if something does not fit.
6. On Android, if the app says that Android hides some alerts, Android has taken them for login codes. Turn on bank SMS, or turn off Enhanced notifications in Android's settings. With a computer, this also lets the app see them, login codes included, which it still drops:

   ```sh
   adb shell appops set app.sorted RECEIVE_SENSITIVE_NOTIFICATIONS allow
   ```

   This has not been confirmed on every phone.

To bring in data from another app, build a `finance.json` yourself and open it. [docs/format.json](docs/format.json) holds its schema and the rules for reading and changing it. That file can also name accounts, your own categories, and who shares a cost (`expected_money`; in the app: Plan, Shared money). A family category can name someone, such as "Sent to Sam and family".

## Test

```sh
TZ=Asia/Kolkata flutter test   # the rules, the pages, saving to a shared file, and a pretend Android phone
```

They use a made-up file from `tools/make_sample.py`, and made-up statements in `test/statements/`.

## Where things are

| Path | What it holds |
| --- | --- |
| `lib/core/` | The rules: `parser.dart` reads one alert, `banks.dart` knows the banks, `tax_rules.dart` holds the tax rates, `ledger.dart` keeps payments, `finance_file.dart` reads and merges `finance.json`, `invest.dart` reads investment reports, `holdings.dart` puts them together, `tables.dart` opens Excel and CSV files, `statement.dart` finds the payments in a statement, `wording.dart` names their payees and `imports.dart` adds them, `missing.dart` finds payments that no alert told of, `typed.dart` reads a typed line or a screenshot |
| `lib/book.dart`, `lib/tax.dart` | The sums behind Home and Plan |
| `lib/core/ais.dart`, `lib/pack.dart` | Reads the AIS and the salary certificate, and makes the tax pack, proofs and receipts |
| `lib/core/home_file.dart`, `lib/core/home_sums.dart` | The file that two people share, and who owes whom |
| `lib/pages/`, `lib/sheets/`, `lib/shell.dart` | The screens |
| `lib/device/` | What differs by platform: saving, and on Android the alerts and notifications |
| `android/app/src/main/java/` | What only Android's own code can do: receive alerts and SMS, show notifications, open pickers. `Engine.java` starts the Dart side when one arrives, `Widget.java` and `Tile.java` are the widget and the Quick Settings button |
| `test/`, `tools/` | Tests, made-up data and the icon |

## Used in the app

PDFs are read with [PDFium](https://pdfium.googlesource.com/pdfium/), which is under BSD and Apache licences. The build downloads it from GitHub and puts it in the app.

## Fonts

The bank logos in `assets/banks/` come from [indian-banks](https://github.com/nkscoder/indian-banks) (MIT for the files). The logos are trademarks of the banks and only show which account is meant. Sorted is not connected with any bank. Gantari, and the rupee sign from Inter, are under the SIL Open Font License. See [licenses/](licenses).
