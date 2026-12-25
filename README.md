# Uhi

Uhi helps solo lawyers handle client messages from WhatsApp. It keeps office hours, sorts people into
new enquiries, clients and ignored, and sends the replies a lawyer approves. Creating and reviewing
contracts comes next.

- `uhi_back`: the Flask server and its MongoDB database
- `uhi_front`: the Flutter app (not started)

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
from inside the app, payments, and the AI features, which will run on the phone.
