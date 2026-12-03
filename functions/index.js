// Cloud Functions: mandan avisos push (Firebase Cloud Messaging) cuando
// cambia algo en el hogar, así llegan aunque la app esté cerrada.
//
// La región se elige al instalar (ver .github/workflows/functions.yml): tiene
// que ser la misma que la de la base de Firestore.

'use strict';

const { initializeApp } = require('firebase-admin/app');
const { getFirestore, FieldValue } = require('firebase-admin/firestore');
const { getMessaging } = require('firebase-admin/messaging');
const { onDocumentWritten } = require('firebase-functions/v2/firestore');
const { setGlobalOptions } = require('firebase-functions/v2');
const logger = require('firebase-functions/logger');
const { notificationsFor } = require('./notify');

initializeApp();
setGlobalOptions({
  region: process.env.FUNCTIONS_REGION || 'us-central1',
  // Uso chico: una sola instancia alcanza y evita costos sorpresa.
  maxInstances: 2,
  memory: '256MiB',
});

const db = getFirestore();

/** Manda los avisos a todos los celulares de cada destinatario. */
async function deliver(hid, list) {
  if (!list.length) return;
  for (const n of list) {
    const userRef = db.collection('users').doc(n.to);
    const user = (await userRef.get()).data() || {};
    // Respeta los interruptores de Ajustes > Avisos.
    if (n.pref && user.prefs && user.prefs[n.pref] === false) continue;
    // Solo si está mirando este hogar (si tiene varios, no mezclar).
    if (user.householdId && user.householdId !== hid) continue;
    const tokens = Object.keys(user.fcmTokens || {});
    if (!tokens.length) continue;
    const res = await getMessaging().sendEachForMulticast({
      tokens,
      notification: { title: n.title, body: n.body },
      android: {
        priority: 'high',
        notification: { channelId: 'movimientos', tag: n.tag, icon: 'ic_notification' },
      },
      data: { tag: n.tag, householdId: hid },
    });
    // Borra los celulares que ya no existen (app desinstalada, etc.).
    const stale = {};
    res.responses.forEach((r, i) => {
      const code = r.error && r.error.code;
      if (code === 'messaging/registration-token-not-registered' ||
          code === 'messaging/invalid-registration-token') {
        stale[`fcmTokens.${tokens[i]}`] = FieldValue.delete();
      }
    });
    if (Object.keys(stale).length) await userRef.update(stale);
    logger.info('aviso', { hid, tag: n.tag, ok: res.successCount, fail: res.failureCount });
  }
}

function watch(path, kind) {
  return onDocumentWritten(path, async (event) => {
    const hid = event.params.hid;
    const id = event.params.id || hid;
    const before = event.data.before.exists ? event.data.before.data() : null;
    const after = event.data.after.exists ? event.data.after.data() : null;
    const household = kind === 'household'
      ? after
      : (await db.collection('households').doc(hid).get()).data();
    await deliver(hid, notificationsFor(kind, id, before, after, household));
  });
}

exports.avisoPagos = watch('households/{hid}/settlements/{id}', 'settlement');
exports.avisoGastos = watch('households/{hid}/expenses/{id}', 'expense');
exports.avisoFijos = watch('households/{hid}/recurring/{id}', 'recurring');
exports.avisoBorrados = watch('households/{hid}/deletions/{id}', 'deletion');
exports.avisoFondo = watch('households/{hid}/fund/{id}', 'fund');
exports.avisoHogar = watch('households/{hid}', 'household');
