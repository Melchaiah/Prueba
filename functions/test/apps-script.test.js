'use strict';
// Prueba el cartero de Apps Script (apps-script/Avisos.gs) simulando los
// servicios de Google: Firestore REST, FCM, la firma de la clave, etc.
const test = require('node:test');
const assert = require('node:assert');
const crypto = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

require('../apps-script/armar.js'); // vuelve a generar Avisos.gs
const code = fs.readFileSync(path.join(__dirname, '..', 'apps-script', 'Avisos.gs'), 'utf8');

const { privateKey, publicKey } = crypto.generateKeyPairSync('rsa', { modulusLength: 2048 });
const sa = {
  project_id: 'proyecto',
  client_email: 'firebase-adminsdk@proyecto.iam.gserviceaccount.com',
  private_key: privateKey.export({ type: 'pkcs8', format: 'pem' }),
};

/** Valor de Firestore REST a partir de un valor común. */
function toValue(v) {
  if (v === null || v === undefined) return { nullValue: null };
  if (typeof v === 'string') return { stringValue: v };
  if (typeof v === 'boolean') return { booleanValue: v };
  if (typeof v === 'number') return Number.isInteger(v) ? { integerValue: String(v) } : { doubleValue: v };
  if (Array.isArray(v)) return { arrayValue: { values: v.map(toValue) } };
  return { mapValue: { fields: toFields(v) } };
}
const toFields = (o) => Object.fromEntries(Object.entries(o).map(([k, v]) => [k, toValue(v)]));

function harness(docs) {
  const calls = { fcm: [], deleted: [], patched: [], tokens: 0 };
  const base = 'https://firestore.googleapis.com/v1/projects/proyecto/databases/(default)/documents';
  const response = (code, body) => ({ getResponseCode: () => code, getContentText: () => (body == null ? '' : JSON.stringify(body)) });
  const cache = {};
  const ctx = {
    Logger: { log: () => {} },
    PropertiesService: { getScriptProperties: () => ({ getProperty: (k) => (k === 'SA_JSON' ? JSON.stringify(sa) : null) }) },
    CacheService: { getScriptCache: () => ({ get: (k) => cache[k] || null, put: (k, v) => { cache[k] = v; } }) },
    LockService: { getScriptLock: () => ({ tryLock: () => true, releaseLock: () => {} }) },
    Utilities: {
      base64EncodeWebSafe: (s) => Buffer.from(typeof s === 'string' ? s : Buffer.from(s)).toString('base64url') + '==',
      computeRsaSha256Signature: (input, key) => [...crypto.sign('RSA-SHA256', Buffer.from(input), key)],
    },
    UrlFetchApp: {
      fetch: (url, opt) => {
        if (url === 'https://oauth2.googleapis.com/token') {
          // La firma del JWT tiene que ser válida con la clave pública.
          const [h, c, sig] = opt.payload.assertion.split('.');
          assert.ok(crypto.verify('RSA-SHA256', Buffer.from(`${h}.${c}`), publicKey, Buffer.from(sig, 'base64url')));
          assert.strictEqual(JSON.parse(Buffer.from(c, 'base64url')).iss, sa.client_email);
          calls.tokens++;
          return response(200, { access_token: 'tok' });
        }
        assert.strictEqual(opt.headers.Authorization, 'Bearer tok');
        if (url === base + ':runQuery') {
          return response(200, Object.entries(docs)
            .filter(([p]) => p.includes('/outbox/'))
            .map(([p, d]) => ({ document: { name: `projects/proyecto/databases/(default)/documents/${p}`, fields: toFields(d) } })));
        }
        if (url.startsWith('https://fcm.googleapis.com/v1/projects/proyecto/messages:send')) {
          const msg = JSON.parse(opt.payload).message;
          calls.fcm.push(msg);
          return msg.token.startsWith('viejo') ? response(404, { error: { status: 'NOT_FOUND' } }) : response(200, { name: 'm' });
        }
        if (opt.method === 'delete') {
          calls.deleted.push(url.split('/documents/')[1]);
          return response(200, {});
        }
        if (opt.method === 'patch') {
          calls.patched.push(decodeURIComponent(url.split('?')[1]));
          return response(200, {});
        }
        const p = url.split('/documents/')[1];
        return docs[p] ? response(200, { fields: toFields(docs[p]) }) : response(404, { error: {} });
      },
    },
    ScriptApp: {},
  };
  vm.createContext(ctx);
  vm.runInContext(code, ctx);
  return { ctx, calls };
}

const house = { name: 'Casa', memberIds: ['leo', 'romy'], members: { leo: { name: 'Leonel' }, romy: { name: 'Romy' } } };

test('Apps Script: lee las novedades, manda los avisos y limpia', () => {
  const now = Date.now();
  const { ctx, calls } = harness({
    'households/h1': house,
    'users/leo': { householdId: 'h1', fcmTokens: { 'tok-leo': 1, 'viejo-1': 2 } },
    'users/romy': { householdId: 'h1', fcmTokens: { 'tok-romy': 1 } },
    'households/h1/outbox/a': {
      kind: 'settlement', docId: 's1', before: null, by: 'romy', at: now - 1000,
      after: { from: 'romy', to: 'leo', amount: 5000000, currency: 'ARS', createdBy: 'romy', status: 'pending' },
    },
    'households/h1/outbox/b': {
      kind: 'expense', docId: 'g1', before: null, by: 'leo', at: now - 500,
      after: { description: 'Súper', amount: 1250000, currency: 'ARS', paidBy: 'leo', isShared: true, updatedBy: 'leo' },
    },
    // Muy vieja: se borra sin avisar.
    'households/h1/outbox/c': {
      kind: 'expense', docId: 'g2', before: null, by: 'leo', at: now - 7 * 3600 * 1000,
      after: { description: 'Viejo', amount: 1, currency: 'ARS', paidBy: 'leo', isShared: true, updatedBy: 'leo' },
    },
  });
  ctx.enviarAvisos();
  const sent = calls.fcm.map((m) => [m.token, m.notification.title, m.android.notification.tag]);
  assert.deepStrictEqual(sent, [
    ['tok-leo', 'Pago para confirmar', 'pago-s1-pendiente'],
    ['viejo-1', 'Pago para confirmar', 'pago-s1-pendiente'],
    ['tok-romy', 'Leonel cargó un gasto', 'gasto-g1-nuevo'],
  ]);
  assert.strictEqual(calls.fcm[0].android.notification.channel_id, 'movimientos');
  assert.deepStrictEqual(calls.deleted.sort(), ['households/h1/outbox/a', 'households/h1/outbox/b', 'households/h1/outbox/c']);
  assert.deepStrictEqual(calls.patched, ['updateMask.fieldPaths=fcmTokens.`viejo-1`']);
  assert.strictEqual(calls.tokens, 1); // el token de acceso se reutiliza
});

test('Apps Script: sin novedades no manda nada', () => {
  const { ctx, calls } = harness({ 'households/h1': house });
  ctx.enviarAvisos();
  assert.deepStrictEqual(calls.fcm, []);
});
