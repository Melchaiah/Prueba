// "Cartero" de avisos: lo ejecuta GitHub Actions cada 5 minutos (ver
// .github/workflows/avisos.yml). Lee las novedades que dejó la app en
// households/{hid}/outbox, decide a quién avisar (notify.js) y manda los
// avisos push por Firebase Cloud Messaging. Todo dentro del plan gratuito.
//
// Credenciales: la clave de la cuenta de servicio de Firebase, en
// GOOGLE_APPLICATION_CREDENTIALS (secreto FIREBASE_SERVICE_ACCOUNT).

'use strict';

const { notificationsFor } = require('./notify');

/** Las novedades de más de esto ya no se avisan (llegarían tarde). */
const MAX_AGE_MS = 6 * 60 * 60 * 1000;

/**
 * Procesa las novedades. Recibe las dependencias para poder probarlo sin
 * Firebase.
 * @param {{hid: string, id: string, data: object}[]} events
 * @param {{household(hid): Promise<object|undefined>, user(uid): Promise<object|undefined>,
 *          send(tokens: string[], n: object, hid: string): Promise<string[]>,
 *          removeTokens(uid: string, tokens: string[]): Promise<void>,
 *          done(event): Promise<void>, now?: number}} deps
 *        send devuelve los tokens que ya no sirven.
 */
async function processOutbox(events, deps) {
  const now = deps.now ?? Date.now();
  const households = new Map();
  const users = new Map();
  const cached = async (map, key, load) => {
    if (!map.has(key)) map.set(key, await load(key));
    return map.get(key);
  };
  let sent = 0;
  // En el orden en que pasaron.
  const sorted = [...events].sort((a, b) => millis(a.data.at) - millis(b.data.at));
  for (const ev of sorted) {
    const d = ev.data;
    const fresh = now - millis(d.at) < MAX_AGE_MS;
    if (fresh) {
      const household = await cached(households, ev.hid, deps.household);
      const list = household
        ? notificationsFor(d.kind, d.docId, d.before || null, d.after || null, household)
        : [];
      for (const n of list) {
        const user = (await cached(users, n.to, deps.user)) || {};
        // Respeta los interruptores de Ajustes > Avisos.
        if (n.pref && user.prefs && user.prefs[n.pref] === false) continue;
        // Solo si está mirando este hogar.
        if (user.householdId && user.householdId !== ev.hid) continue;
        const tokens = Object.keys(user.fcmTokens || {});
        if (!tokens.length) continue;
        const stale = await deps.send(tokens, n, ev.hid);
        sent++;
        if (stale.length) {
          await deps.removeTokens(n.to, stale);
          for (const t of stale) delete user.fcmTokens[t];
        }
      }
    }
    await deps.done(ev);
  }
  return sent;
}

/** Milisegundos de un Timestamp de Firestore, un número o nada. */
function millis(at) {
  if (!at) return 0;
  if (typeof at === 'number') return at;
  if (typeof at.toMillis === 'function') return at.toMillis();
  return 0;
}

async function main() {
  const { initializeApp } = require('firebase-admin/app');
  const { getFirestore, FieldValue } = require('firebase-admin/firestore');
  const { getMessaging } = require('firebase-admin/messaging');
  initializeApp();
  const db = getFirestore();

  const snap = await db.collectionGroup('outbox').limit(300).get();
  const events = snap.docs.map((d) => ({ hid: d.ref.parent.parent.id, id: d.id, ref: d.ref, data: d.data() }));
  if (!events.length) {
    console.log('Sin novedades.');
    return;
  }
  const sent = await processOutbox(events, {
    household: async (hid) => (await db.collection('households').doc(hid).get()).data(),
    user: async (uid) => (await db.collection('users').doc(uid).get()).data(),
    send: async (tokens, n, hid) => {
      const res = await getMessaging().sendEachForMulticast({
        tokens,
        notification: { title: n.title, body: n.body },
        android: {
          priority: 'high',
          notification: { channelId: 'movimientos', tag: n.tag, icon: 'ic_notification' },
        },
        data: { tag: n.tag, householdId: hid },
      });
      const stale = [];
      res.responses.forEach((r, i) => {
        const code = r.error && r.error.code;
        if (code === 'messaging/registration-token-not-registered' ||
            code === 'messaging/invalid-registration-token') stale.push(tokens[i]);
        else if (r.error) console.warn('No se pudo mandar', n.tag, code);
      });
      return stale;
    },
    removeTokens: async (uid, stale) => {
      const update = {};
      for (const t of stale) update[`fcmTokens.${t}`] = FieldValue.delete();
      await db.collection('users').doc(uid).update(update);
    },
    done: (ev) => ev.ref.delete(),
  });
  console.log(`Novedades: ${events.length}. Avisos mandados: ${sent}.`);
}

if (require.main === module) {
  main().catch((e) => {
    console.error(e);
    process.exit(1);
  });
}

module.exports = { processOutbox };
