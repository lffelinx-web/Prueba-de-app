// Builds the emulator ruleset: the proposed fragment plus minimal stand-ins for the
// existing nodes the rules depend on. Production rules are NOT read or changed here.
import { readFileSync, writeFileSync } from 'node:fs';

const propuesta = JSON.parse(readFileSync(new URL('../reglas-propuestas.json', import.meta.url)));
const reglas = {
  rules: {
    // Stand-ins: each user reads only their own access record; clients are private.
    ca_accesos: { $uid: { '.read': 'auth != null && auth.uid === $uid' } },
    ca_clientes: { '.read': "auth != null && root.child('ca_accesos').child(auth.uid).child('activo').val() === true" },
    ...propuesta.rules,
  },
};
writeFileSync(new URL('reglas-emulador.json', import.meta.url), JSON.stringify(reglas, null, 2));
