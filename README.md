# AFLAH Admin Panel

The back office for the [AFLAH store](https://aflah.net), built with Flutter Web on Firebase (project `aflahecom`). It manages the catalog, orders, stock, customers and business accounts, and the money side: payments, credit, returns, invoices and statements.

**Live:** https://admin.aflah.net. Only admin accounts can sign in (see [Admin access](#admin-access)).

## Features

| Area | What it does |
|---|---|
| Dashboard and reports | Revenue, orders, stock alerts, sales and profit reports, PDF and Excel downloads |
| Orders | Search and filter, place orders for customers, order progress (placed, packed, on the way, delivered), delivery paid in full, part paid or on credit, credit dates customers propose, changing quantities before packing, discounts, full or partial returns, deleted orders log |
| Invoices and receipts | Invoice and payment receipt PDFs, invoice register |
| Credit | Outstanding balances, statements of account (PDF) |
| Catalog | Products with sizes, stock and photos; categories; promotions slider. Images are uploaded to Firebase Storage or given as a URL |
| Stock | Stock levels, warehouses, purchases from suppliers |
| Customers | Customers and business accounts, reviews to moderate, back-in-stock requests |
| Settings | Delivery charges, new order email list |

Layouts are responsive: on phones the sidebar becomes a slide-out menu and tables become cards.

The client handover guide for the store and this panel is in the store repo: `docs/AFLAH_Handover_Guide.md`.

## Run and deploy

```bash
flutter pub get
flutter run -d chrome --web-port 5051   # development (port 5051 is allowed by the API key)
flutter test                            # end-to-end flows at phone / tablet / desktop sizes
./deploy_firebase.sh                    # build and publish to Firebase Hosting
```

`deploy_firebase.sh` publishes to the Firebase Hosting site `aflah-admin`, which serves https://admin.aflah.net and the test address https://aflah-admin.web.app.

This repo also holds the security rules for both apps:

```bash
firebase deploy --only firestore:rules --project aflahecom   # firestore.rules
firebase deploy --only storage --project aflahecom           # storage.rules
gsutil cors set storage.cors.json gs://aflahecom.firebasestorage.app   # which sites may load images
```

The Firebase browser API key only accepts requests from aflah.net, www.aflah.net, admin.aflah.net, the two `.web.app` test addresses and localhost ports 8080 and 5051. Add any new address in Google Cloud console → APIs & Services → Credentials, and in `storage.cors.json`.

## New order emails

When a customer places an order on the store, the Cloud Function `onOrderCreated` (in `functions/`) emails everyone on the list in admin → Settings → New order emails (`settings/notifications`; aflahadmin@gmail.com until a list is saved). Orders entered in the admin panel are not emailed. The Send test email button calls `sendTestOrderEmail`.

Emails are sent from aflahadmin@gmail.com with a Gmail app password kept in Secret Manager. To change the password, create a new app password for that account, then:

```bash
firebase functions:secrets:set GMAIL_APP_PASSWORD --project aflahecom   # answer Y to redeploy the functions
```

Deploy and test the functions:

```bash
cd functions && npm install && npm test && cd ..
firebase deploy --only functions --project aflahecom
```

## Structure

```
lib/
  main.dart              providers, router, sign-in guard
  data/                  Firestore repositories, company details
  models/                category, product, order (status, payments, credit, returns), users
  state/                 stores for auth, catalog, orders, users; report calculations
  services/              PDF and Excel exports, image uploads, browser download
  widgets/               shell, tables, charts, invoice view, dialogs
  screens/               one file per page
tool/admin_claims/       grant or revoke admin access (Firebase Admin SDK)
functions/               Cloud Functions: new order emails
```

## Admin access

Only accounts with the custom claim `admin: true` can sign in to the panel. The Firestore rules (`firestore.rules`) and Storage rules (`storage.rules`) check the same claim. A `users/{uid}` profile cannot make anyone an admin. Customers can read the catalog, and can read and write only their own profile, addresses, cart and orders.

The claim is set with the Firebase Admin SDK, never from an app:

```bash
cd tool/admin_claims
gcloud auth application-default login   # once, with an account on the aflahecom project
npm install
node admin_claims.js grant  someone@example.com   # they then sign in again
node admin_claims.js revoke someone@example.com   # also signs them out
node admin_claims.js list
```

Grant the claim before you deploy rules that require it, or the current admins lose access.
