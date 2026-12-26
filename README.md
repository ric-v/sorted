# Sorted

An Android app that keeps track of your money from the alerts your bank already sends. It reads payment notifications and bank SMS on the phone, sorts them into categories, and keeps everything in one file, `finance.json`, in a folder you choose, such as Google Drive.

<p><img src="docs/images/home.png" width="24%" alt="Home, with the money left this month"> <img src="docs/images/review.png" width="24%" alt="Review, one payment at a time"> <img src="docs/images/plan.png" width="24%" alt="Plan overview"> <img src="docs/images/budget.png" width="24%" alt="Budget by category"></p>

The pictures show made-up data.

## What it does

- **Captures payments** from the apps you switch on, and from bank SMS if you allow it. The same payment told by two apps is counted once.
- **Asks for a tag** when it does not know a payment, and passes the tag on to payments that look alike.
- **Plans**: safe to spend today, budget, payday steps, loan, investments and net worth, subscriptions, weekly summary, shared costs, F&O results and an Indian tax estimate.
- **Reminds** you of bills, budgets that are nearly used, and loose ends at the end of the day.

It is written for Indian banks and rupees. Kotak, HDFC, ICICI, IDFC First, Yes Bank and Federal (Scapia) are recognised by name. Others can be added in `Parser.java`.

## Privacy

- The app has no internet permission. It writes to the file you picked, and Drive or another app does the syncing.
- Login codes are dropped before anything is stored. Only their count is kept.
- SMS reading is off until you switch it on. Only messages from bank senders are opened.
- Long numbers in alert texts are masked.
- `finance.json` holds your finances in plain text, so keep it in a private folder.

## Build

There is no Gradle and no Android Studio. On Ubuntu:

```sh
sudo apt install openjdk-21-jdk-headless aapt apksigner zipalign dalvik-exchange android-sdk-platform-23 libandroid-json-java

# Once: make your own signing key, and keep it outside the repository.
keytool -genkeypair -keystore ~/sorted.p12 -storetype PKCS12 -alias sorted -keyalg RSA -keysize 3072 -validity 10000 -dname CN=Sorted
nano ~/sorted.pass    # the password you chose, on one line

./build.sh ~/sorted.p12 ~/sorted.pass sorted.apk
adb install -r sorted.apk
```

The app id is `app.sorted`. To build under another id, put `package=com.example.sorted` in a file called `local.properties`. Android updates an installed app only when the id and the signing key stay the same and `versionCode` in `AndroidManifest.xml` goes up, so keep the key safe.

## Set up

1. Open the app and follow the steps in Setup: notification access, the apps to read, bank SMS, and where to save.
2. To start with your own history, load a `finance.json` there. [docs/format.json](docs/format.json) holds its schema and the rules for reading and changing it.
3. If Setup says that Android hides some alerts, Android has taken them for login codes. This lets the app see them, login codes included, which it still drops:

   ```sh
   adb shell appops set app.sorted RECEIVE_SENSITIVE_NOTIFICATIONS allow
   ```

   This has not been confirmed on every phone.

Names come from your file: accounts, your own categories, and who shares a cost (`expected_money`). A family category can name someone, such as "Sent to Sam and family".

## Test

```sh
test/run.sh                          # the parser, the merge and the saving, without a phone
python3 tools/preview.py /tmp/shots  # the pages in a desktop browser (needs Playwright)
```

Both use a made-up file from `tools/make_sample.py`.

## Where things are

| Path | What it holds |
| --- | --- |
| `src/app/sorted/Parser.java` | Reads one alert: amount, payee, account, category |
| `src/app/sorted/Intake.java`, `Ledger.java` | What an alert changes, and everything the phone keeps |
| `src/app/sorted/Portable.java`, `App.java` | Merging with `finance.json`, and saving it safely |
| `src/app/sorted/Listener.java`, `Sms.java`, `Alerts.java` | Notifications and SMS coming in, and the notes going out |
| `src/app/sorted/MainActivity.java` | The window, and the bridge the pages call as `Phone` |
| `assets/` | The pages: plain HTML, CSS and JavaScript |
| `test/`, `tools/` | Tests, made-up data and the browser preview |

## Fonts

Gantari and JetBrains Mono are under the SIL Open Font License. See [licenses/](licenses).
