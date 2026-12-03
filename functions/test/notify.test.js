'use strict';
const test = require('node:test');
const assert = require('node:assert');
const { notificationsFor, money } = require('../notify');

const house = { memberIds: ['leo', 'romy'], members: { leo: { name: 'Leonel' }, romy: { name: 'Romy' } } };

test('formato de montos', () => {
  assert.strictEqual(money(15200000, 'ARS'), '$ 152.000');
  assert.strictEqual(money(1250, 'USD'), 'US$ 12,50');
  assert.strictEqual(money(-500, 'ARS'), '-$ 5');
});

test('pago: pedido de confirmación, confirmado y rechazado', () => {
  const p = { from: 'romy', to: 'leo', amount: 5000000, currency: 'ARS', createdBy: 'romy', status: 'pending' };
  let n = notificationsFor('settlement', 's1', null, p, house);
  assert.deepStrictEqual(n.map((x) => [x.to, x.title, x.tag]), [['leo', 'Pago para confirmar', 'pago-s1-pendiente']]);
  assert.match(n[0].body, /Romy dice que te pagó \$ 50\.000/);

  n = notificationsFor('settlement', 's1', p, { ...p, status: 'confirmed' }, house);
  assert.deepStrictEqual(n.map((x) => [x.to, x.body]), [['romy', 'Leonel confirmó el pago de $ 50.000.']]);
  n = notificationsFor('settlement', 's1', p, { ...p, status: 'rejected' }, house);
  assert.strictEqual(n[0].title, 'Pago no confirmado');
  // Reenviado después de un rechazo: vuelve a pedir confirmación.
  n = notificationsFor('settlement', 's1', { ...p, status: 'rejected' }, p, house);
  assert.strictEqual(n[0].title, 'Pago para confirmar');
});

test('gastos: nuevo, modificado y pedidos de borrado', () => {
  const g = { description: 'Súper', amount: 1250000, currency: 'ARS', paidBy: 'romy', isShared: true, updatedBy: 'romy' };
  let n = notificationsFor('expense', 'g1', null, g, house);
  assert.deepStrictEqual(n.map((x) => [x.to, x.title, x.pref]), [['leo', 'Romy cargó un gasto', 'notifyExpenses']]);
  // Personal: no se avisa.
  assert.deepStrictEqual(notificationsFor('expense', 'g2', null, { ...g, isShared: false }, house), []);

  n = notificationsFor('expense', 'g1', g, { ...g, amount: 1300000, updatedBy: 'leo' }, house);
  assert.deepStrictEqual(n.map((x) => [x.to, x.title]), [['romy', 'Leonel modificó un gasto']]);
  // Cambiar solo datos de control no es una modificación.
  assert.deepStrictEqual(notificationsFor('expense', 'g1', g, { ...g, public: true }, house), []);

  const req = { by: 'leo', at: 1 };
  n = notificationsFor('expense', 'g1', g, { ...g, deleteRequest: req }, house);
  assert.deepStrictEqual(n.map((x) => [x.to, x.title]), [['romy', 'Leonel quiere borrar un gasto']]);
  n = notificationsFor('expense', 'g1', { ...g, deleteRequest: req }, { ...g, deleteRequestClosedBy: 'romy' }, house);
  assert.deepStrictEqual(n.map((x) => [x.to, x.title]), [['leo', 'Pedido de borrado rechazado']]);
  // Si lo retira quien lo pidió, no se avisa.
  n = notificationsFor('expense', 'g1', { ...g, deleteRequest: req }, { ...g, deleteRequestClosedBy: 'leo' }, house);
  assert.deepStrictEqual(n, []);
});

test('registro de borrados, fondo y pedido de borrar datos', () => {
  const r = { description: 'Cena', amount: 4200000, currency: 'ARS', deletedBy: 'romy', requestedBy: 'leo' };
  let n = notificationsFor('deletion', 'expenses_c', null, r, house);
  assert.deepStrictEqual(n.map((x) => [x.to, x.title]), [['leo', 'Gasto borrado']]);
  n = notificationsFor('deletion', 'expenses_c', null, { ...r, requestedBy: null }, house);
  assert.strictEqual(n[0].title, 'Romy borró un gasto');
  n = notificationsFor('deletion', 'expenses_c', r, { ...r, restoredBy: 'leo' }, house);
  assert.deepStrictEqual(n.map((x) => [x.to, x.title]), [['romy', 'Leonel restauró un gasto']]);

  n = notificationsFor('fund', 'f1', null, { memberId: 'leo', createdBy: 'leo', amount: 30000000, currency: 'ARS', note: 'Semana' }, house);
  assert.deepStrictEqual(n.map((x) => [x.to, x.title, x.body]), [['romy', 'Leonel puso plata en el fondo', '$ 300.000 · Semana']]);

  n = notificationsFor('household', 'h', { ...house }, { ...house, wipe: { requestedBy: 'romy', scope: 'all' } }, house);
  assert.deepStrictEqual(n.map((x) => [x.to, x.title]), [['leo', 'Pedido para borrar datos']]);
});
