// Builds ../ejemplo-publico.json: the 31 real products as a valid publication of
// catalogo_comercial_publico (what the iOS module writes after confirming every product).
import { readFileSync, writeFileSync } from 'node:fs';

const real = JSON.parse(readFileSync(new URL('../../../Recursos/CatalogoComercialReal/catalogo_real.json', import.meta.url)));
const orden = ['celulares', 'pantallas', 'motos', 'bicis', 'otros'];
const ids = Object.keys(real.productos).sort((a, b) => {
  const x = real.productos[a], y = real.productos[b];
  return orden.indexOf(x.categoria) - orden.indexOf(y.categoria) || x.orden - y.orden;
});
const productos = {};
for (const id of ids) productos[id] = real.productos[id];
const ejemplo = {
  meta: {
    esquema: 1,
    version: 1,
    publicado: Date.UTC(2026, 11, 18, 18, 0, 0),
    totalProductos: ids.length,
    publicacionId: '-NxEjemploPublicacion1',
  },
  productos,
};
writeFileSync(new URL('../ejemplo-publico.json', import.meta.url), JSON.stringify(ejemplo, null, 2) + '\n');
