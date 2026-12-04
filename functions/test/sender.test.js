'use strict';
const test = require('node:test');
const assert = require('node:assert');
const { processOutbox } = require('../sender');

const house = { memberIds: ['leo', 'romy'], members: { leo: { name: 'Leonel' }, romy: { name: 'Romy' } } };

function deps(users, now = 1000000) {
  const sent = [];
  const removed = [];
  const finished = [];
  return {
    sent, removed, finished,
    now,
    household: async () => house,
    user: async (uid) => users[uid],
    send: async (tokens, n) => {
      sent.push({ tokens, tag: n.tag, title: n.title });
      return tokens.filter((t) => t.startsWith('viejo'));
    },
    removeTokens: async (uid, t) => removed.push([uid, t]),
    done: async (ev) => finished.push(ev.id),
  };
}

const pago = {
  kind: 'settlement', docId: 's1', before: null, by: 'romy', at: 999000,
  after: { from: 'romy', to: 'leo', amount: 100, currency: 'ARS', createdBy: 'romy', status: 'pending' },
};

test('manda el aviso a los celulares del otro y borra la novedad', async () => {
  const d = deps({ leo: { householdId: 'h', fcmTokens: { tok1: 1, viejo: 2 } } });
  const n = await processOutbox([{ hid: 'h', id: 'e1', data: pago }], d);
  assert.strictEqual(n, 1);
  assert.deepStrictEqual(d.sent[0].tokens.sort(), ['tok1', 'viejo']);
  assert.strictEqual(d.sent[0].tag, 'pago-s1-pendiente');
  assert.deepStrictEqual(d.removed, [['leo', ['viejo']]]); // token que ya no existe
  assert.deepStrictEqual(d.finished, ['e1']);
});

test('respeta los interruptores, el hogar que está mirando y la antigüedad', async () => {
  const gasto = {
    kind: 'expense', docId: 'g1', before: null, by: 'romy', at: 999000,
    after: { description: 'Súper', amount: 100, currency: 'ARS', paidBy: 'romy', isShared: true, updatedBy: 'romy' },
  };
  let d = deps({ leo: { householdId: 'h', fcmTokens: { t: 1 }, prefs: { notifyExpenses: false } } });
  assert.strictEqual(await processOutbox([{ hid: 'h', id: 'e1', data: gasto }], d), 0);
  assert.deepStrictEqual(d.finished, ['e1']);

  d = deps({ leo: { householdId: 'otro', fcmTokens: { t: 1 } } });
  assert.strictEqual(await processOutbox([{ hid: 'h', id: 'e1', data: pago }], d), 0);

  // Una novedad de hace más de 6 horas se descarta sin avisar.
  d = deps({ leo: { householdId: 'h', fcmTokens: { t: 1 } } }, 999000 + 7 * 3600 * 1000);
  assert.strictEqual(await processOutbox([{ hid: 'h', id: 'e1', data: pago }], d), 0);
  assert.deepStrictEqual(d.finished, ['e1']);
});
