// Builds the complete ruleset to test: the production rules outside the catalogue (copied in
// ../reglas-produccion-actuales.json) plus the commercial catalogue fragment
// (../reglas-propuestas.json, which already includes the tablet clause published in Dec 2026).
// Writes it for the emulator and as ../reglas-combinadas-propuestas.json: that file must be
// identical to the rules currently published (= ../propuesta-tablets/reglas-combinadas-con-tablets.json).
// Nothing here talks to the real Firebase project.
//
// With VARIANTE_FORMULAS=1 it instead builds the *proposal* that also accepts the tiered weekly
// formula for cell phones (× 0.0591 up to $8,000, × 0.0545 above), keeping the previous formula
// valid. That variant is written for the emulator and, for review only, to
// ../propuesta-formulas/reglas-combinadas-con-formula-escalonada.json. It is not published anywhere.
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';

const leer = (ruta) => JSON.parse(readFileSync(new URL(ruta, import.meta.url)));
const produccion = leer('../reglas-produccion-actuales.json');
const propuesta = leer('../reglas-propuestas.json');

for (const nodo of Object.keys(propuesta.rules)) {
  if (nodo in produccion.rules) throw new Error(`El nodo ${nodo} ya existe en producción; no se sobrescribe.`);
}

const P = "newData.parent().child('precioContado').val()";
const W = "newData.child('pagoSemanal').val()";
/** The previous weekly formula, as published: round(P × 3 / 64). */
export const CLAUSULA_SEMANAL_ANTERIOR = `${P} * 3 + 32 - ${W} * 64 >= 0 && ${P} * 3 + 32 - ${W} * 64 < 64`;
/** Previous formula OR the tiered one: round(P × 0.0591) up to 8,000, round(P × 0.0545) above. */
export const CLAUSULA_SEMANAL_ESCALONADA = `((${CLAUSULA_SEMANAL_ANTERIOR}) || (${P} <= 8000 && ${P} * 591 + 5000 - ${W} * 10000 >= 0 && ${P} * 591 + 5000 - ${W} * 10000 < 10000) || (${P} > 8000 && ${P} * 545 + 5000 - ${W} * 10000 >= 0 && ${P} * 545 + 5000 - ${W} * 10000 < 10000))`;

const formulas = process.env.VARIANTE_FORMULAS === '1';
if (formulas) {
  const nodo = propuesta.rules.catalogo_comercial_publico.productos.$id.financiamiento;
  if (nodo['.validate'].split(CLAUSULA_SEMANAL_ANTERIOR).length !== 2) throw new Error('No se encontró la cláusula del pago semanal.');
  nodo['.validate'] = nodo['.validate'].replace(CLAUSULA_SEMANAL_ANTERIOR, () => CLAUSULA_SEMANAL_ESCALONADA);
}

const combinadas = { rules: { ...produccion.rules, ...propuesta.rules } };
const texto = JSON.stringify(combinadas, null, 2) + '\n';
writeFileSync(new URL('reglas-emulador.json', import.meta.url), texto);
if (formulas) {
  mkdirSync(new URL('../propuesta-formulas/', import.meta.url), { recursive: true });
  writeFileSync(new URL('../propuesta-formulas/reglas-combinadas-con-formula-escalonada.json', import.meta.url), texto);
} else {
  writeFileSync(new URL('../reglas-combinadas-propuestas.json', import.meta.url), texto);
}
