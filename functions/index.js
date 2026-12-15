// AFLAH Cloud Functions.
//
// onOrderCreated: when a customer places an order on the store, email
// everyone on the list in admin -> Settings (settings/notifications), or
// the default address until a list is saved.
// sendTestOrderEmail: the "Send test email" button in admin -> Settings.
//
// Emails go out through the Gmail account aflahadmin@gmail.com, using an
// app password kept in Secret Manager as GMAIL_APP_PASSWORD:
//   firebase functions:secrets:set GMAIL_APP_PASSWORD --project aflahecom

const { setGlobalOptions } = require('firebase-functions/v2');
const { onDocumentCreated } = require('firebase-functions/v2/firestore');
const { onCall, HttpsError } = require('firebase-functions/v2/https');
const { defineSecret } = require('firebase-functions/params');
const logger = require('firebase-functions/logger');
const { initializeApp } = require('firebase-admin/app');
const { getFirestore } = require('firebase-admin/firestore');
const nodemailer = require('nodemailer');

const { DEFAULT_EMAIL, recipients, orderEmail } = require('./email');

initializeApp();
// Same region as the Firestore database.
setGlobalOptions({ region: 'asia-south1', maxInstances: 5 });

const gmailPassword = defineSecret('GMAIL_APP_PASSWORD');

function transport() {
  return nodemailer.createTransport({
    host: 'smtp.gmail.com',
    port: 465,
    secure: true,
    // Google shows app passwords in groups of four; spaces don't belong.
    auth: { user: DEFAULT_EMAIL, pass: gmailPassword.value().replace(/\s+/g, '') },
  });
}

async function orderRecipients() {
  const snap = await getFirestore().doc('settings/notifications').get();
  return recipients(snap.exists ? snap.data() : null);
}

// Everyone on the list is in Bcc, so nobody sees the others' addresses;
// To is the sending account itself.
async function send(to, mail) {
  await transport().sendMail({
    from: `"AFLAH Orders" <${DEFAULT_EMAIL}>`,
    to: DEFAULT_EMAIL,
    bcc: to,
    ...mail,
  });
}

exports.onOrderCreated = onDocumentCreated(
  { document: 'orders/{orderId}', secrets: [gmailPassword] },
  async (event) => {
    const order = event.data && event.data.data();
    if (!order) return;
    // Orders an admin enters in the panel are already known to the admins.
    if (order.createdBy === 'admin') return;
    const id = event.params.orderId;
    const to = await orderRecipients();
    if (to.length === 0) {
      logger.warn(`Order ${id}: nobody on the new order email list`);
      return;
    }
    try {
      await send(to, orderEmail(id, order));
      logger.info(`Order ${id}: emailed ${to.length} address(es)`);
    } catch (e) {
      logger.error(`Order ${id}: email failed`, e);
    }
  },
);

exports.sendTestOrderEmail = onCall(
  { secrets: [gmailPassword] },
  async (request) => {
    if (!request.auth || request.auth.token.admin !== true) {
      throw new HttpsError('permission-denied', 'Admins only.');
    }
    const to = await orderRecipients();
    if (to.length === 0) {
      throw new HttpsError('failed-precondition',
        'Add an email address to the list first.');
    }
    const sample = orderEmail('TEST_000000', {
      customer: { name: 'Test Customer', email: 'customer@example.com' },
      address: {
        phone: '+974 0000 0000', line1: 'Building 1, Street 2',
        zone: '00', area: 'Test Area', city: 'Doha',
      },
      lines: [{ name: 'Sample product', variant: '1 L', quantity: 2,
        unitPrice: 25, unit: 'piece' }],
      subtotal: 50, shipping: 0, total: 50,
      paymentMethod: 'Cash on Delivery',
    });
    try {
      await send(to, {
        ...sample,
        subject: 'Test: AFLAH new order emails are working',
      });
    } catch (e) {
      logger.error('Test email failed', e);
      throw new HttpsError('failed-precondition',
        'Gmail refused to send. Check the app password for ' +
        `${DEFAULT_EMAIL} (GMAIL_APP_PASSWORD).`);
    }
    return { sentTo: to.length };
  },
);
