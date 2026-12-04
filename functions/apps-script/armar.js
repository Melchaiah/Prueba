// Arma el archivo para pegar en Google Apps Script: la lógica de avisos
// (notify.js) + el cartero (cartero.js). Uso: node apps-script/armar.js
'use strict';
const fs = require('fs');
const path = require('path');

const notify = fs.readFileSync(path.join(__dirname, '..', 'notify.js'), 'utf8')
  .replace("'use strict';", '')
  .replace(/module\.exports = [^\n]*\n/, '');
const cartero = fs.readFileSync(path.join(__dirname, 'cartero.js'), 'utf8');
const out = `// Gastos en Pareja: cartero de avisos (generado con apps-script/armar.js; no editar a mano).\n\n${cartero}\n// ------------------------------------------- Lógica de avisos (notify.js)\n${notify}`;
fs.writeFileSync(path.join(__dirname, 'Avisos.gs'), out);
console.log('Listo: apps-script/Avisos.gs');
