# AFLAH Admin Panel (prototype)

A clickable Flutter Web prototype of the back office for the [AFLAH storefront](https://udaytejach.github.io/aflah/). It uses dummy data only. Every change is kept in memory and resets when the page reloads.

**Live preview:** https://udaytejach.github.io/aflah-admin/
**Demo login:** `admin@aflah.qa` / `aflah2026`. The fields are pre-filled, so just press **Sign in**.

## Features

| Page | What it does | Downloads |
|---|---|---|
| Dashboard | 30-day revenue and orders compared with the previous 30 days, orders to fulfil, stock alerts, revenue chart, recent orders, top products | – |
| Orders | Search, filter by status, date and payment, pages of 20, multi-select with bulk status update | Excel (orders + order lines), PDF list, bulk invoice PDFs, bulk packing slips |
| Order detail | One-click "Mark as next step", any status with a note, status timeline, customer and delivery details, mark paid or refund, internal note | Invoice PDF, packing slip PDF, invoice preview |
| Products | Search by name, ID or SKU; filter by category, stock and visibility; show or hide in store; bulk hide, show or delete | Excel (products + stock by variant), PDF |
| Add / edit product | Details, category, sizes with price, stock and SKU, images, badge, tags, bestseller, visibility | – |
| Categories | Add, edit, delete (move products to another category or delete them), reorder, show or hide | Excel, PDF |
| Invoices | Invoice register with month and payment filters, totals billed and awaiting payment, preview | Single or bulk invoice PDFs, register as Excel or PDF |
| Reports | 7 / 30 / 90 days, this or last month, all time, or a custom range. KPIs, daily revenue, sales by category, payment methods, status, top products, areas, top customers | PDF sales report, Excel workbook with 9 sheets |

Layouts are responsive: on phones the sidebar becomes a slide-out menu and tables become cards.

## Run and deploy

```bash
flutter pub get
flutter run -d chrome   # development
flutter test            # end-to-end flows at phone / tablet / desktop sizes
./deploy.sh             # build and publish to GitHub Pages (gh-pages branch)
```

## Structure

```
lib/
  main.dart              providers, router, sign-in guard
  data/                  seed catalog (mirrors the storefront), seed orders, company details, repositories
  models/                category, product (variants with stock), order (status history, payment)
  state/                 catalog, orders and auth stores; sales report calculations
  services/              Excel (excel), PDF (pdf), browser download, export definitions
  widgets/               shell, tables, KPI tiles, charts, invoice view
  screens/               one file per page
```

## Firebase integration plan (after approval)

Screens never touch data directly. They go through `CatalogRepository` and `OrderRepository` in `lib/data/repositories.dart`.

1. Add `firebase_core`, `cloud_firestore`, `firebase_auth` and `firebase_storage`.
2. Implement `FirestoreCatalogRepository` and `FirestoreOrderRepository`. The models already have `toMap()` for the `categories`, `products` and `orders` collections. Then swap them in `main.dart`.
3. Replace `AuthStore` with Firebase Auth, with admin users checked by custom claim.
4. Upload product images to Firebase Storage instead of pasting image URLs.
5. The storefront then reads the same collections, so admin changes appear in the store immediately.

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
