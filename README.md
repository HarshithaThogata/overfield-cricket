# Overfield Cricket

[Open the live web app](https://overfield-cricket.overfield-cricket.workers.dev/)

The web app is built with Flutter and Dart. The hosted backend uses Cloudflare Workers, D1, and Workers AI. Local development uses Node.js and SQLite.

Overfield Cricket has tournament listings, in-app team applications, and city scoreboards. Organizers can publish and edit listings, open or close applications, and review entries. Match creators can update their scoreboards. Players must sign in to browse tournament listings and search city scoreboards. An optional international scoreboard is provided by IPL.com.

Public pages start empty. The production database has no sample records. Automated tests use disposable databases. New city coverage depends on real organizers posting matches and scores.

Personal scoring, tournament standings, player records, training, grounds, bookmarks, and backup remain available. Personal data is kept in the current browser profile and origin. Public registrations and scores are kept in the server database. Copying a personal backup does not export other users' applications or the server database.

## Local web beta

From the project folder, with Flutter 3.50+ and Node.js 24:

```text
flutter pub get
flutter test
dart analyze lib test
node --test server/app.test.mjs
flutter build web --no-web-resources-cdn
node server/app.mjs
```

Open http://127.0.0.1:8090. Use the Node server for the community features so the browser and database share the same site address. The default server is reachable only on this computer.

## Hosting with Docker and SQLite

Deploy the Docker image behind an HTTPS host with persistent storage. Set `OVERFIELD_PUBLIC_ORIGIN` to the full public origin, such as `https://overfield.example.com`. The server uses the host's `PORT`, or 8090 when unset. Attach a writable persistent volume at `/var/lib/overfield`. Check `/api/health` to verify the service is running. Keep regular backups of the database volume, including SQLite's WAL when taking live filesystem snapshots.

Build the Flutter web bundle before creating the Docker image. Run one app instance against the SQLite volume. If the app runs behind a reverse proxy, keep the app server reachable only from that proxy. Configure the proxy to replace `X-Forwarded-For` with one verified visitor IP, then set `OVERFIELD_TRUSTED_PROXY_IPS` to the comma-separated exact addresses of the immediate proxies. Confirm that two visitors behind the proxy have separate sign-in limits.

Before inviting users, restore a verified copy of the beta database on the host and set `OVERFIELD_MODERATOR_IDS` to the verified IDs from that restored database. Confirm that the owner can sign in and open **Manage users**, and that a new regular account cannot. Check **overfieldcricket@gmail.com** in the Home footer and try a tournament application and live scorecard from a phone.

Account passwords are salted and hashed. Application contact information is shown only to the relevant organizer. The beta uses community-posted data and organizer-entered scores. It does not automatically discover every city tournament, verify self-reported organizers, or offer payments or push notifications.

### Mobile storefronts

The Home footer buttons show browser-install instructions during the beta. After each store listing is live, replace that store's button with its official download badge and link the badge directly to the published Overfield Cricket listing. Verify each link before shipping the updated footer.

## Password recovery

While signed in, go to **Account → Recovery code** to create and save a one-time code. If you forget your password, choose **Forgot password?** on the sign-in screen and use that code to set a new password.

## Online AI Coach

For Safari and Android, the server can send a coaching question to Cloudflare Workers AI. Use a Cloudflare Workers Free account. In Workers AI, select **Use REST API** and create a token restricted to that account with **Workers AI Read**. Set the account ID and token as server environment variables named `CLOUDFLARE_ACCOUNT_ID` and `CLOUDFLARE_API_TOKEN`, then restart the server. Keep the token in the server’s secret settings and out of the Flutter bundle and Git.

Only the chosen focus and typed question are sent to Cloudflare. Online coaching requires an Overfield sign-in. The beta limits online coaching to 12 requests per account and 500 requests per day across the app. When online AI is unavailable, the built-in practice drills remain accessible. Supported desktop Chrome can still run its own on-device model.

## Report review

Set `OVERFIELD_MODERATOR_IDS` to your trusted Overfield account IDs, separated by commas. For a local setup, the same list can go in `moderator-ids.txt` inside the server’s data directory. The environment setting takes precedence. Use the numeric account ID shown under Account and restart the server after setting it. Reporting requires a signed-in account. The **Review reports** button appears only for configured moderators, who can dismiss reports, hide a listing, or restore it. Hiding a tournament also removes its linked scorecards from public browsing until the tournament is restored.

## Account administration

In **Account → Manage users**, moderators can search account names and IDs, view contact information individually for support, and suspend or restore regular accounts. The directory records new sign-up dates and leaves unknown legacy dates blank. Suspension ends active sessions and blocks sign-in while preserving existing public listings and past scores. The server checks moderator access on each administration request.

With Workers AI enabled, the local beta can triage up to 20 reported listings per UTC day. It sends a redacted excerpt of public listing text and counts of report reasons to Cloudflare. Reporter details and private report notes stay in Overfield. The queue groups reports by listing and puts suggested higher-priority items first. Hiding listings, restoring them, and suspending accounts still require a moderator’s decision.
