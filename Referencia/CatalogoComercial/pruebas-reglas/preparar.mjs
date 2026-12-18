// Builds the complete ruleset to test: the current production rules (copied in
// ../reglas-produccion-actuales.json) plus the commercial catalogue fragment.
// Writes it for the emulator and as ../reglas-combinadas-propuestas.json, ready to review.
// Nothing here talks to the real Firebase project.
import { readFileSync, writeFileSync } from 'node:fs';

const leer = (ruta) => JSON.parse(readFileSync(new URL(ruta, import.meta.url)));
const produccion = leer('../reglas-produccion-actuales.json');
const propuesta = leer('../reglas-propuestas.json');

for (const nodo of Object.keys(propuesta.rules)) {
  if (nodo in produccion.rules) throw new Error(`El nodo ${nodo} ya existe en producción; no se sobrescribe.`);
}
const combinadas = { rules: { ...produccion.rules, ...propuesta.rules } };
const texto = JSON.stringify(combinadas, null, 2) + '\n';
writeFileSync(new URL('reglas-emulador.json', import.meta.url), texto);
writeFileSync(new URL('../reglas-combinadas-propuestas.json', import.meta.url), texto);
