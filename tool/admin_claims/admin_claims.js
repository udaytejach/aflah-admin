// Grants or revokes the `admin: true` custom claim, which the admin panel
// and the Firestore and Storage rules check. Runs with the Firebase Admin
// SDK, so only someone with access to the Google Cloud project can use it.
//
//   gcloud auth application-default login        # once
//   npm install
//   node admin_claims.js grant  someone@example.com
//   node admin_claims.js revoke someone@example.com
//   node admin_claims.js check  someone@example.com
//   node admin_claims.js list
//
// A grant takes effect at the person's next sign-in (the panel refreshes
// the token at sign-in). A revoke also ends their sessions; a token already
// issued can still pass the rules until it expires, within the hour.
import { initializeApp, applicationDefault } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';

const projectId = process.env.FIREBASE_PROJECT || 'aflahecom';
initializeApp({ credential: applicationDefault(), projectId });
const auth = getAuth();

const [command, email] = process.argv.slice(2);

async function user() {
  if (!email) throw new Error(`Usage: node admin_claims.js ${command} <email>`);
  return auth.getUserByEmail(email.trim().toLowerCase());
}

async function grant() {
  const u = await user();
  await auth.setCustomUserClaims(u.uid, { ...(u.customClaims || {}), admin: true });
  console.log(`${u.email} is now an admin. They must sign in again.`);
}

async function revoke() {
  const u = await user();
  const { admin, ...rest } = u.customClaims || {};
  await auth.setCustomUserClaims(u.uid, Object.keys(rest).length ? rest : null);
  await auth.revokeRefreshTokens(u.uid);
  console.log(`${u.email} is no longer an admin and has been signed out.`);
}

async function check() {
  const u = await user();
  const yes = u.customClaims?.admin === true;
  console.log(`${u.email}: ${yes ? 'admin' : 'not admin'}${u.disabled ? ' (disabled)' : ''}`);
}

async function list() {
  let page;
  let found = 0;
  do {
    page = await auth.listUsers(1000, page?.pageToken);
    for (const u of page.users) {
      if (u.customClaims?.admin === true) {
        found++;
        console.log(`${u.email || u.uid}${u.disabled ? ' (disabled)' : ''}`);
      }
    }
  } while (page.pageToken);
  if (!found) console.log('No admins.');
}

const commands = { grant, revoke, check, list };
if (!commands[command]) {
  console.error('Usage: node admin_claims.js grant|revoke|check <email> | list');
  process.exit(2);
}
commands[command]().catch((e) => {
  console.error(e.code === 'auth/user-not-found' ? `No account for ${email}.` : e.message);
  process.exit(1);
});
