# Terms, Privacy Policy and Stored Data

If other people use your server, you decide what happens to their data, and you
are the one they ask about it. This page shows how to publish your own terms and
privacy policy, and lists what an instance stores so you can write them.

Both are optional. NinerLog ships no texts, and as long as you add none, nobody
is asked to accept anything. Whether you need them depends on who uses your
server and where; for a server only you use, you most likely do not.

## Publishing your documents

Put Markdown files next to `docker-compose.yml`. Create the folder yourself
(`mkdir -p legal/terms legal/privacy`), before the first start if you can. If
Docker had to create it, it belongs to root; `sudo chown -R "$USER" legal` gives it
back to you.

```
legal/
├── terms/
│   ├── 2027-03-01.en.md
│   └── 2027-03-01.de.md
└── privacy/
    ├── 2027-03-01.en.md
    └── 2027-03-01.de.md
```

- Publish terms, a privacy policy, or both. Leave out the folder you don't need.
- The file name is the date the text takes effect (00:00 UTC) and its language
  (`en` or `de`). One language is enough.
- Start the text with a `# Title`.
- The API runs as an unprivileged user, so the files must be readable for everyone:
  `chmod -R a+rX legal`.

Then restart the API and check that it read them:

```bash
docker compose restart api
docker compose exec api wget -qO- http://localhost:3000/api/v1/legal
```

A misnamed or empty file stops the API at startup, and the log says which one.

The API reads the files only when it starts, so restart it after every change.

To keep the files elsewhere, set `LEGAL_DOCS_DIR` in `.env` and run
`docker compose up -d api`. A restart alone does not pick up changes to `.env`.

## What your pilots see

- New accounts tick one box per document when they sign up.
- Existing accounts are asked the next time they open the app.
- Until then the logbook stays closed, but anyone can still export their data,
  download attached files, delete their account and sign out.
- Everyone can read the documents without signing in, at `/legal/terms` and
  `/legal/privacy`.

**Admin → Config** shows the versions in effect and how many accounts have not
accepted them yet.

Clients older than this feature cannot show the documents. They display a message
that sends the pilot to the web app; accepting there unblocks every client.

## Changing a document

Add a new file with a new date and **keep the old one**. The app compares the two
and shows each pilot only what changed since the version they accepted, with the
full text one tap away. If the old file is gone, they get the full text instead.

Never edit a version that is already in effect, and leave numbers out of your
headings: inserting a section would mark every later heading as changed.

To stop asking, empty the folder and restart the API.

## What an instance stores

Use this as the starting point for your own privacy policy.

### In the database

| Data | Kept |
|------|------|
| Account: name, email address, password hash, settings, passkeys, two-factor secret (encrypted when `TOTP_ENCRYPTION_KEY` is set) | Until the account is deleted |
| Logbook: flights, aircraft, licences, credentials including medical class and expiry date, attached files, people, custom rules and reports, imports with file names | Until the pilot deletes it or the account. "Delete all data" keeps custom rules and reports |
| Strict logbook mode only: earlier versions of changed flights, and deleted flights | Until the account is deleted, even after "Delete all data" |
| Instructor signatures: name, certificate number, signature image, email address, time, IP address, browser | As long as the flight |
| Quick Log sessions: aircraft, airfields, times. A location the pilot shares is only used to find the airfield and is not stored | Until the pilot deletes all data or the account |
| Cloud backup destinations: address, encrypted credentials, time and result of each run | Until the pilot deletes the destination or the account |
| Single sign-on: identity provider, the pilot's identifier and email address there | Until the account is deleted |
| Signed-in devices: IP address, browser, times | While signed in, then 24 hours |
| Emails sent: address, kind, result | 24 hours; a permanently rejected address until it is lifted or the account is deleted |
| Reminders sent: kind, occasion, time | Until the pilot deletes all data or the account |
| Answers to requests an app may repeat | 24 hours |
| Notes that an entry was deleted, without its content, so that other devices delete it too | 90 days |
| Accounts whose address was never confirmed (only with SMTP configured) | 31 days: a reminder after one day, deletion 30 days later |
| Which versions of your documents an account accepted, and when | Until the account is deleted |
| Admin audit log: which admin did what to which account, and when | No fixed period. Name and email address of an account are removed when it is deleted |

Deleting an account removes its rows at once.

### Outside the database, and up to you

| Data | Default |
|------|---------|
| Container logs. The web server and API log IP address, address requested and account ID | Kept until the container is recreated. Set a limit in Docker, for example `max-size` and `max-file` of the `json-file` driver |
| Database dumps in `BACKUP_PATH` | Every 6 hours, the last 30, which is 7.5 days. A deleted account stays in them until they are pruned |
| Copies you make of those dumps elsewhere | Whatever you set there |
| Your mail server's logs | Whatever is set there |

### Who else is involved

- With single sign-on, your identity provider learns of every sign-in.
- The web app loads map images from OpenStreetMap when a pilot opens a map. Their
  servers see the pilot's IP address and the area shown.
- The API downloads public airport data and checks GitHub for new releases. No
  pilot data is sent.
- Cloud backups go only where a pilot sends them. See
  [CLOUD_BACKUPS.md](CLOUD_BACKUPS.md).

Pilots see most of this themselves under **Your data** in the app, with the
periods your server enforces.
