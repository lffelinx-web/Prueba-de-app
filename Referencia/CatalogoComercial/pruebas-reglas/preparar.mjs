// Builds the complete ruleset to test: the current production rules (copied in
// ../reglas-produccion-actuales.json) plus the commercial catalogue fragment.
// Writes it for the emulator and as ../reglas-combinadas-propuestas.json, ready to review.
// Nothing here talks to the real Firebase project.
//
// With VARIANTE_TABLETS=1 it instead builds the *proposal* that also accepts `tab-` ids in
// "Otros artículos" (tablets). That variant is written for the emulator and, for review only,
// to ../propuesta-tablets/reglas-combinadas-con-tablets.json. It is not published anywhere.
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';

const leer = (ruta) => JSON.parse(readFileSync(new URL(ruta, import.meta.url)));
const produccion = leer('../reglas-produccion-actuales.json');
const propuesta = leer('../reglas-propuestas.json');

for (const nodo of Object.keys(propuesta.rules)) {
  if (nodo in produccion.rules) throw new Error(`El nodo ${nodo} ya existe en producción; no se sobrescribe.`);
}

export const CLAUSULA_PREFIJO = "$id.beginsWith(newData.child('categoria').val() === 'celulares' ? 'cel-' : newData.child('categoria').val() === 'pantallas' ? 'pan-' : newData.child('categoria').val() === 'motos' ? 'mot-' : newData.child('categoria').val() === 'bicis' ? 'bic-' : 'otr-')";
export const CLAUSULA_TABLETS = `(${CLAUSULA_PREFIJO} || (newData.child('categoria').val() === 'otros' && $id.beginsWith('tab-')))`;

const tablets = process.env.VARIANTE_TABLETS === '1';
if (tablets) {
  const nodo = propuesta.rules.catalogo_comercial_publico.productos.$id;
  if (nodo['.validate'].split(CLAUSULA_PREFIJO).length !== 2) throw new Error('No se encontró la cláusula del prefijo.');
  nodo['.validate'] = nodo['.validate'].replace(CLAUSULA_PREFIJO, () => CLAUSULA_TABLETS);
}

const combinadas = { rules: { ...produccion.rules, ...propuesta.rules } };
const texto = JSON.stringify(combinadas, null, 2) + '\n';
writeFileSync(new URL('reglas-emulador.json', import.meta.url), texto);
if (tablets) {
  mkdirSync(new URL('../propuesta-tablets/', import.meta.url), { recursive: true });
  writeFileSync(new URL('../propuesta-tablets/reglas-combinadas-con-tablets.json', import.meta.url), texto);
} else {
  writeFileSync(new URL('../reglas-combinadas-propuestas.json', import.meta.url), texto);
}
