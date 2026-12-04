// Gastos en Pareja: cartero de avisos (generado con apps-script/armar.js; no editar a mano).

// ---------------------------------------------------------------------------
// Cartero de avisos para Google Apps Script (gratis, con tu cuenta de Google).
// Revisa cada 1 minuto las novedades que deja la app en Firestore
// (households/{hid}/outbox) y manda los avisos push por Firebase Cloud
// Messaging. Usa la clave de la cuenta de servicio de Firebase, guardada en
// Propiedades de la secuencia de comandos con el nombre SA_JSON.
//
// Funciones para ejecutar a mano desde el editor:
//   instalar()     crea el activador que corre enviarAvisos() cada minuto.
//   probar()       revisa que la clave funcione (no manda nada).
//   desinstalar()  borra el activador.
// ---------------------------------------------------------------------------

var MAX_AGE_MS = 6 * 60 * 60 * 1000;

function instalar() {
  desinstalar();
  ScriptApp.newTrigger('enviarAvisos').timeBased().everyMinutes(1).create();
  Logger.log('Listo: el cartero corre cada 1 minuto.');
  probar();
}

function desinstalar() {
  ScriptApp.getProjectTriggers().forEach(function (t) {
    if (t.getHandlerFunction() === 'enviarAvisos') ScriptApp.deleteTrigger(t);
  });
}

function probar() {
  var sa = cuenta_();
  var pendientes = leerNovedades_(sa);
  Logger.log('La clave funciona (proyecto ' + sa.project_id + '). Novedades pendientes: ' + pendientes.length);
}

function enviarAvisos() {
  // Si una vuelta tarda, que la siguiente no la pise.
  var lock = LockService.getScriptLock();
  if (!lock.tryLock(1000)) return;
  try {
    var sa = cuenta_();
    var events = leerNovedades_(sa);
    if (!events.length) return;
    var sent = procesar_(sa, events, Date.now());
    Logger.log('Novedades: ' + events.length + '. Avisos mandados: ' + sent + '.');
  } finally {
    lock.releaseLock();
  }
}

/** Misma lógica que functions/sender.js (processOutbox), sin promesas. */
function procesar_(sa, events, now) {
  var households = {};
  var users = {};
  var sent = 0;
  events.sort(function (a, b) { return (a.data.at || 0) - (b.data.at || 0); });
  events.forEach(function (ev) {
    var d = ev.data;
    if (now - (d.at || 0) < MAX_AGE_MS) {
      if (!(ev.hid in households)) households[ev.hid] = leerDoc_(sa, 'households/' + ev.hid);
      var household = households[ev.hid];
      var list = household
        ? notificationsFor(d.kind, d.docId, d.before || null, d.after || null, household)
        : [];
      list.forEach(function (n) {
        if (!(n.to in users)) users[n.to] = leerDoc_(sa, 'users/' + n.to) || {};
        var user = users[n.to];
        if (n.pref && user.prefs && user.prefs[n.pref] === false) return;
        if (user.householdId && user.householdId !== ev.hid) return;
        var tokens = Object.keys(user.fcmTokens || {});
        if (!tokens.length) return;
        var stale = [];
        tokens.forEach(function (t) {
          if (mandar_(sa, t, n, ev.hid) === 'stale') stale.push(t);
        });
        sent++;
        if (stale.length) {
          borrarTokens_(sa, n.to, stale);
          stale.forEach(function (t) { delete user.fcmTokens[t]; });
        }
      });
    }
    borrar_(sa, ev.name);
  });
  return sent;
}

// ------------------------------------------------------------ Credenciales

function cuenta_() {
  var raw = PropertiesService.getScriptProperties().getProperty('SA_JSON');
  if (!raw) throw new Error('Falta la propiedad SA_JSON con la clave de Firebase.');
  return JSON.parse(raw);
}

function token_(sa) {
  var cache = CacheService.getScriptCache();
  var cached = cache.get('token');
  if (cached) return cached;
  var now = Math.floor(Date.now() / 1000);
  var b64 = function (s) { return Utilities.base64EncodeWebSafe(s).replace(/=+$/, ''); };
  var header = b64(JSON.stringify({ alg: 'RS256', typ: 'JWT' }));
  var claims = b64(JSON.stringify({
    iss: sa.client_email,
    scope: 'https://www.googleapis.com/auth/datastore https://www.googleapis.com/auth/firebase.messaging',
    aud: 'https://oauth2.googleapis.com/token',
    iat: now,
    exp: now + 3600,
  }));
  var input = header + '.' + claims;
  var signature = b64(Utilities.computeRsaSha256Signature(input, sa.private_key));
  var res = UrlFetchApp.fetch('https://oauth2.googleapis.com/token', {
    method: 'post',
    payload: {
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
      assertion: input + '.' + signature,
    },
    muteHttpExceptions: true,
  });
  if (res.getResponseCode() !== 200) throw new Error('No se pudo autenticar: ' + res.getContentText());
  var token = JSON.parse(res.getContentText()).access_token;
  cache.put('token', token, 3000); // 50 minutos
  return token;
}

function api_(sa, method, url, body) {
  var res = UrlFetchApp.fetch(url, {
    method: method,
    contentType: 'application/json',
    headers: { Authorization: 'Bearer ' + token_(sa) },
    payload: body ? JSON.stringify(body) : undefined,
    muteHttpExceptions: true,
  });
  return { code: res.getResponseCode(), body: res.getContentText() ? JSON.parse(res.getContentText()) : null };
}

// --------------------------------------------------------------- Firestore

function base_(sa) {
  return 'https://firestore.googleapis.com/v1/projects/' + sa.project_id + '/databases/(default)/documents';
}

function leerNovedades_(sa) {
  var r = api_(sa, 'post', base_(sa) + ':runQuery', {
    structuredQuery: { from: [{ collectionId: 'outbox', allDescendants: true }], limit: 300 },
  });
  if (r.code !== 200) throw new Error('No se pudieron leer las novedades: ' + JSON.stringify(r.body));
  return (r.body || []).filter(function (x) { return x.document; }).map(function (x) {
    var name = x.document.name; // .../households/{hid}/outbox/{id}
    var parts = name.split('/');
    return { name: name, hid: parts[parts.length - 3], data: fields_(x.document.fields) };
  });
}

function leerDoc_(sa, path) {
  var r = api_(sa, 'get', base_(sa) + '/' + path);
  return r.code === 200 ? fields_(r.body.fields) : null;
}

function borrar_(sa, name) {
  api_(sa, 'delete', 'https://firestore.googleapis.com/v1/' + name);
}

function borrarTokens_(sa, uid, tokens) {
  // Campos en la máscara que no van en el cuerpo = se borran.
  var mask = tokens.map(function (t) {
    return 'updateMask.fieldPaths=' + encodeURIComponent('fcmTokens.`' + t + '`');
  }).join('&');
  api_(sa, 'patch', base_(sa) + '/users/' + uid + '?' + mask, { fields: {} });
}

/** Valores de la API REST de Firestore a objetos comunes. */
function value_(v) {
  if (v == null) return null;
  if ('stringValue' in v) return v.stringValue;
  if ('integerValue' in v) return Number(v.integerValue);
  if ('doubleValue' in v) return v.doubleValue;
  if ('booleanValue' in v) return v.booleanValue;
  if ('nullValue' in v) return null;
  if ('timestampValue' in v) return new Date(v.timestampValue).getTime();
  if ('mapValue' in v) return fields_(v.mapValue.fields);
  if ('arrayValue' in v) return (v.arrayValue.values || []).map(value_);
  return null;
}

function fields_(f) {
  var out = {};
  Object.keys(f || {}).forEach(function (k) { out[k] = value_(f[k]); });
  return out;
}

// --------------------------------------------------------------------- FCM

/** Manda un aviso a un celular. Devuelve 'ok', 'stale' (ya no existe) o 'error'. */
function mandar_(sa, token, n, hid) {
  var r = api_(sa, 'post', 'https://fcm.googleapis.com/v1/projects/' + sa.project_id + '/messages:send', {
    message: {
      token: token,
      notification: { title: n.title, body: n.body },
      android: {
        priority: 'HIGH',
        notification: { channel_id: 'movimientos', tag: n.tag, icon: 'ic_notification' },
      },
      data: { tag: n.tag, householdId: hid },
    },
  });
  if (r.code === 200) return 'ok';
  var status = r.body && r.body.error && r.body.error.status;
  if (r.code === 404 || status === 'NOT_FOUND' || status === 'UNREGISTERED') return 'stale';
  Logger.log('No se pudo mandar ' + n.tag + ': ' + JSON.stringify(r.body));
  return 'error';
}

// ------------------------------------------- Lógica de avisos (notify.js)
// Qué aviso mandar (y a quién) cuando cambia un documento. Es lógica pura,
// sin Firebase, para poder probarla: index.js la conecta con Firestore y FCM.
//
// Cada aviso lleva una "tag". La app usa la misma tag cuando muestra el aviso
// por su cuenta (con la app abierta), así Android reemplaza uno por el otro
// en vez de mostrarlo dos veces.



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

