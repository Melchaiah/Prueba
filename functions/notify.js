// Qué aviso mandar (y a quién) cuando cambia un documento. Es lógica pura,
// sin Firebase, para poder probarla: index.js la conecta con Firestore y FCM.
//
// Cada aviso lleva una "tag". La app usa la misma tag cuando muestra el aviso
// por su cuenta (con la app abierta), así Android reemplaza uno por el otro
// en vez de mostrarlo dos veces.

'use strict';

const SYMBOLS = { ARS: '$', USD: 'US$', EUR: '€', BRL: 'R$', UYU: '$U', CLP: 'CLP$', MXN: 'MX$' };

/** Monto en centavos como "$ 12.345" (o "$ 12.345,50" si tiene centavos). */
function money(cents, currency) {
  const sign = cents < 0 ? '-' : '';
  const abs = Math.abs(Math.round(cents || 0));
  const whole = Math.floor(abs / 100).toString().replace(/\B(?=(\d{3})+(?!\d))/g, '.');
  const dec = abs % 100;
  const symbol = SYMBOLS[currency] || '$';
  return `${sign}${symbol} ${whole}${dec ? ',' + String(dec).padStart(2, '0') : ''}`;
}

/** Datos del hogar que hacen falta: ids y nombres. */
function people(household) {
  const ids = (household && household.memberIds) || [];
  const members = (household && household.members) || {};
  const name = (id) => (members[id] && members[id].name) || 'Tu pareja';
  return { ids, name };
}

const others = (ids, ...exclude) => ids.filter((id) => !exclude.includes(id));

/** Campos que no cambian "el gasto" en sí (control interno). */
const CONTROL = new Set(['deleteRequest', 'deleteRequestClosedBy', 'updatedBy', 'public']);

function content(doc) {
  const out = {};
  for (const k of Object.keys(doc || {}).sort()) if (!CONTROL.has(k)) out[k] = doc[k];
  return JSON.stringify(out);
}

/**
 * Avisos para un cambio.
 * @param {string} kind settlement | expense | recurring | deletion | fund | household
 * @param {string} id   id del documento
 * @param {object|null} before
 * @param {object|null} after
 * @param {object} household datos del hogar (memberIds, members)
 * @returns {{to: string, title: string, body: string, tag: string, pref?: string}[]}
 */
function notificationsFor(kind, id, before, after, household) {
  const { ids, name } = people(household);
  const out = [];
  const push = (to, title, body, tag, pref) => out.push({ to, title, body, tag, ...(pref ? { pref } : {}) });

  switch (kind) {
    case 'settlement': {
      if (!after || !after.createdBy) break;
      const amt = money(after.amount, after.currency);
      const author = after.createdBy;
      const wasPending = before && before.status === 'pending';
      if (after.status === 'pending' && !wasPending) {
        const text = author === after.from
          ? `${name(author)} dice que te pagó ${amt}. ¿Lo recibiste?`
          : `${name(author)} registró que le pagaste ${amt}. ¿Es correcto?`;
        for (const to of others(ids, author)) push(to, 'Pago para confirmar', text, `pago-${id}-pendiente`);
      } else if (wasPending && after.status === 'confirmed') {
        const who = name(others(ids, author)[0]);
        push(author, 'Pago confirmado', `${who} confirmó el pago de ${amt}.`, `pago-${id}-confirmado`);
      } else if (wasPending && after.status === 'rejected') {
        const who = name(others(ids, author)[0]);
        push(author, 'Pago no confirmado', `${who} no confirmó el pago de ${amt}.`, `pago-${id}-rechazado`);
      }
      break;
    }

    case 'expense':
    case 'recurring': {
      if (!after) break; // los borrados se avisan desde el registro de borrados
      const amt = money(after.amount, after.currency);
      const label = `"${after.description}" (${amt})`;
      const author = after.updatedBy || after.paidBy;
      if (!before) {
        if (!after.isShared) break;
        const what = kind === 'recurring' ? 'cargó un gasto fijo' : 'cargó un gasto';
        for (const to of others(ids, author)) {
          push(to, `${name(author)} ${what}`, `${after.description} · ${amt}`, `gasto-${id}-nuevo`, 'notifyExpenses');
        }
        break;
      }
      const req = after.deleteRequest;
      const oldReq = before.deleteRequest;
      if (req && req.by && !oldReq) {
        if (after.paidBy !== req.by) {
          push(after.paidBy, `${name(req.by)} quiere borrar un gasto`,
            `${label}. Entrá a la app para aceptar o rechazar.`, `gasto-${id}-borrar`);
        }
      } else if (!req && oldReq && oldReq.by) {
        // Si lo retiró quien lo pidió, no hay nada que avisar.
        if (after.deleteRequestClosedBy !== oldReq.by) {
          push(oldReq.by, 'Pedido de borrado rechazado',
            `${name(after.paidBy)} prefirió dejar ${label}.`, `gasto-${id}-borrar-no`);
        }
      } else if (after.updatedBy && content(before) !== content(after)) {
        for (const to of others(ids, after.updatedBy)) {
          if (after.isShared || after.paidBy === to) {
            push(to, `${name(after.updatedBy)} modificó un gasto`, label, `gasto-${id}-editado`, 'notifyExpenses');
          }
        }
      }
      break;
    }

    case 'deletion': {
      if (!after) break;
      const label = `"${after.description}" (${money(after.amount, after.currency)})`;
      if (!before) {
        for (const to of others(ids, after.deletedBy)) {
          if (to === after.requestedBy) {
            push(to, 'Gasto borrado', `${name(after.deletedBy)} aceptó borrar ${label}.`, `borrado-${id}`);
          } else {
            push(to, `${name(after.deletedBy)} borró un gasto`,
              `${label}. Queda en el registro de gastos borrados.`, `borrado-${id}`);
          }
        }
      } else if (!before.restoredBy && after.restoredBy) {
        for (const to of others(ids, after.restoredBy)) {
          push(to, `${name(after.restoredBy)} restauró un gasto`, label, `borrado-${id}-restaurado`);
        }
      }
      break;
    }

    case 'fund': {
      if (before || !after) break;
      const who = name(after.memberId);
      const title = after.amount < 0 ? `${who} sacó plata del fondo` : `${who} puso plata en el fondo`;
      const body = money(Math.abs(after.amount), after.currency) + (after.note ? ` · ${after.note}` : '');
      for (const to of others(ids, after.createdBy)) push(to, title, body, `fondo-${id}`, 'notifyExpenses');
      break;
    }

    case 'household': {
      const w = after && after.wipe;
      if (w && w.requestedBy && !(before && before.wipe)) {
        for (const to of others(ids, w.requestedBy)) {
          push(to, 'Pedido para borrar datos',
            `${name(w.requestedBy)} pidió borrar datos del hogar. Entrá a la app para responder.`, 'borrado-datos');
        }
      }
      break;
    }
  }
  return out;
}

module.exports = { notificationsFor, money };
