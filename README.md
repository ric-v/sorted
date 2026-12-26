# Sorted

An app that keeps track of your money in one file you own, `finance.json`. It runs on Android, iPhone, Windows, Mac, Linux and in a browser. On Android it also fills itself: it reads payment notifications and bank SMS on the phone and sorts them into categories.

<p><img src="docs/images/home.png" width="24%" alt="Home, with the money left this month"> <img src="docs/images/review.png" width="24%" alt="Review, one payment at a time"> <img src="docs/images/plan.png" width="24%" alt="Plan overview"> <img src="docs/images/budget.png" width="24%" alt="Budget by category"></p>
<p><img src="docs/images/wide.png" width="98%" alt="Home on a computer"></p>

The pictures show made-up data.

## On each platform

| | Finds payments by itself | Where finance.json is |
| --- | --- | --- |
| Android 8 and later | Yes, from notifications and SMS | A file you choose, such as one in Google Drive |
| Windows, Mac, Linux | No | A file you choose, such as one in a folder that Drive keeps in sync |
| iPhone, iPad | No, iOS does not let apps read alerts | In the app. Import and export it by hand |
| Browser | No | In the browser. Import and export it by hand |

Everything else works everywhere: search, tagging, review, budgets and plans. When two devices use the same file, each change is merged and the newer one wins.

## What it does

- **Captures payments** from the apps you switch on, and from bank SMS if you allow it. The same payment told by two apps is counted once.
- **Asks for a tag** when it does not know a payment, and passes the tag on to payments that look alike.
- **Plans**: safe to spend today, budget, payday steps, loan, investments and net worth, subscriptions, weekly summary, shared costs, F&O results and an Indian tax estimate.
- **Reminds** you of bills, budgets that are nearly used, and loose ends at the end of the day.

It is written for Indian banks and rupees. Kotak, HDFC, ICICI, IDFC First, Yes Bank and Federal (Scapia) are recognised by name. Others can be added in `lib/core/parser.dart`.

## Privacy

- The app never goes online. On Android it does not even have the internet permission. It writes to the file you picked, and Drive or another app does the syncing.
- Login codes are dropped before anything is stored. Only their count is kept.
- On Android, SMS reading is off until you switch it on. Only messages from bank senders are opened.
- Long numbers in alert texts are masked.
- `finance.json` holds your finances in plain text, so keep it in a private folder.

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

1. Open Setup, under the icon next to the search. On Android it leads through notification access, the apps to read, bank SMS and where to save. Elsewhere it asks for your `finance.json`.
2. To start with your own history, load a `finance.json` there. [docs/format.json](docs/format.json) holds its schema and the rules for reading and changing it.
3. On Android, if Setup says that Android hides some alerts, Android has taken them for login codes. This lets the app see them, login codes included, which it still drops:

   ```sh
   adb shell appops set app.sorted RECEIVE_SENSITIVE_NOTIFICATIONS allow
   ```

   This has not been confirmed on every phone.

Names come from your file: accounts, your own categories, and who shares a cost (`expected_money`). A family category can name someone, such as "Sent to Sam and family".

## Test

```sh
TZ=Asia/Kolkata flutter test   # the rules, the pages, saving to a shared file, and a pretend Android phone
```

They use a made-up file from `tools/make_sample.py`.

## Where things are

| Path | What it holds |
| --- | --- |
| `lib/core/` | The rules: `parser.dart` reads one alert, `ledger.dart` keeps payments, `finance_file.dart` reads and merges `finance.json` |
| `lib/book.dart`, `lib/tax.dart` | The sums behind Home and Plan |
| `lib/pages/`, `lib/sheets/`, `lib/shell.dart` | The screens |
| `lib/device/` | What differs by platform: saving, and on Android the alerts and notifications |
| `android/app/src/main/java/` | What only Android's own code can do: receive alerts and SMS, show notifications, open pickers. `Engine.java` starts the Dart side when one arrives |
| `test/`, `tools/` | Tests, made-up data and the icon |

## Fonts

Gantari, and the rupee sign from Inter, are under the SIL Open Font License. See [licenses/](licenses).
