# Uhi

Uhi helps solo lawyers handle client messages from WhatsApp. It keeps office hours, sorts people into
new enquiries, clients and ignored, and sends the replies a lawyer approves. Creating and reviewing
contracts comes next.

- `uhi_back`: the Flask server and its MongoDB database
- `uhi_front`: the Flutter app for Android

## Run the server

You need Python 3.11 or newer and a MongoDB database.

```
cd uhi_back
python -m venv venv
venv\Scripts\activate          # Windows. On Linux or macOS: source venv/bin/activate
pip install -r requirements-dev.txt
copy .env.example .env         # Linux or macOS: cp .env.example .env
```

Fill in `.env`. The MongoDB password belongs only there. Then:

```
flask --app main create-indexes
flask --app main run
flask --app main run-worker    # in a second window
```

The worker must always be running. The server saves each WhatsApp message on arrival, and the worker
sorts it and sends the closed notice.

Tests need a MongoDB on this computer. They create their own database and remove it afterwards:

```
python -m pytest
```

## Run the app

You need Flutter 3.50 or newer and an Android phone with Android 11 or newer.

```
cd uhi_front
flutter pub get
flutter run --release
```

To make the APK:

```
flutter build apk --release --target-platform android-arm64
```

It is saved as `build/app/outputs/flutter-apk/app-release.apk`. GitHub also builds one for every change:
open Actions, choose the newest "App checks and APK" run and download `uhi-apk`. Each of those is signed
with a different temporary key, so Android asks you to uninstall the old one first, which also deletes
the downloaded AI models. APKs built on your own computer update in place.

The first screen offers sample messages, which need no account and no server. To use a real server, tap
Server on the sign-in screen, or build it in with `--dart-define=UHI_SERVER=https://your-server`. To use
the server on your own computer, run it with `flask --app main run --host 0.0.0.0` and enter
`http://` and your computer's Wi-Fi address with `:5000`.

Tests: `flutter analyze` and `flutter test`.

### The offline AI

The models are downloaded once from Hugging Face in Settings and then run on the phone:

| | File | Size | Licence on its page |
|---|---|---|---|
| Small | [Gemma 4 E2B, abliterated](https://huggingface.co/csabag76/gemma-4-E2B-it-abliterated-litert-lm) | 2.6 GB | Apache 2.0 |
| Larger | [Gemma 4 E4B, abliterated](https://huggingface.co/olekk/gemma-4-E4B-it-abliterated-litert-lm) | 3.7 GB | Apache 2.0, but its page also says research and personal use only |

Settle the larger model's terms before charging for Uhi. The addresses are in
`uhi_front/lib/utils/uhi_ai.dart`. The AI can only write into the reply box or a summary. Sending is
always the lawyer's own tap.

## Test it online for free with Railway

Railway's free plan gives $5 of use a month without a card. Uhi's two services together use about
130 MB of memory when quiet, roughly $1.50 a month. They never sleep, because they stay connected to the
database, so WhatsApp messages arrive without a delay.

1. In MongoDB Atlas, open Network Access and allow `0.0.0.0/0`, because Railway's free plan has no fixed
   address. The database password is then its only protection, so use a long, random one.
2. Create a Railway project from this GitHub repository. Set the root directory to `/uhi_back` and the
   config file to `/uhi_back/railway.json`. Generate a public domain for it.
3. Add a second service from the same repository, with the same root directory and the config file
   `/uhi_back/railway.worker.json`. It needs no domain.
4. Give both services the same variables from `.env.example`, plus `WEB_CONCURRENCY=1`. Set
   `TRUSTED_HOSTS` to your Railway domain and `healthcheck.railway.app`, separated by a comma.
   `APP_ENV=production` also requires the three `META_` values, so keep
   `development` until you have them, and use only made-up messages until then.

## Connect a number

A lawyer picks a new or existing number in the app. After Meta has approved the number, connect it with:

```
flask --app main link-number lawyer@example.com PHONE_NUMBER_ID
```

In the Meta developer app, set the webhook address to `https://YOUR-SERVER/api/webhooks/whatsapp` and
subscribe to `messages`, `smb_message_echoes` and `history`. Until a number is connected, a reply returns
a link that opens WhatsApp with the text already written.

## Good to know

- Message text, file names and WhatsApp tokens are encrypted with `ENCRYPTION_KEY`. Names and phone
  numbers are not. Losing the key makes saved messages unreadable.
- Messages from ignored people are dropped before anything is saved. If WhatsApp sends only a user id
  for someone added by phone number, Uhi can't match them, so they arrive as a new enquiry.
- A reply marked `uncertain` may or may not have reached the client. Uhi never resends it by itself.

## Not built yet

Email confirmation and password reset, downloading attachments, phone notifications, connecting a number
from inside the app, payments, creating and reviewing contracts, and talking to Uhi from WhatsApp.
