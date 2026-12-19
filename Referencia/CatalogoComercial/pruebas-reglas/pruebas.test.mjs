// Rules tests for the commercial catalogue, run against Firebase Emulator Suite only.
// Payloads mirror what CatalogoComercialStore / FuenteFirebaseCatalogo write (Swift Codable).
import { after, before, beforeEach, describe, test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { assertFails, assertSucceeds, initializeTestEnvironment } from '@firebase/rules-unit-testing';

const PUB = 'catalogo_comercial_publico';
const ADM = 'catalogo_comercial_admin';
const ejemploPublico = JSON.parse(readFileSync(new URL('../ejemplo-publico.json', import.meta.url)));
const catalogoReal = JSON.parse(readFileSync(new URL('../../../Recursos/CatalogoComercialReal/catalogo_real.json', import.meta.url)));

let env;
const accesos = {
  admin: { activo: true, rol: 'admin', perfilId: 'admin' },
  admin2: { activo: true, rol: 'admin', perfilId: 'admin2' },
  inactivo: { activo: false, rol: 'admin', perfilId: 'inactivo' },
  asesor: { activo: true, rol: 'asesor', perfilId: 'asesor' },
};

const db = (uid) => (uid ? env.authenticatedContext(uid) : env.unauthenticatedContext()).database();
const ahora = () => Date.now();
let contador = 0;
const pushId = () => `-Ntest${String(++contador).padStart(6, '0')}`;

/** A draft as `ProductoComercial` encodes it. */
const borrador = (extra = {}) => ({
  id: 'cel-samsung-galaxy-a07-128-gb', categoria: 'celulares', marca: 'Samsung', modelo: 'Galaxy A07 128 GB',
  descripcion: '4 GB RAM · 128 GB', precioContado: 3399, oferta: { activa: true, precioAnterior: 3499 },
  disponibilidad: 'disponible', visible: true, imagenURL: '', orden: 1,
  notasInternas: 'Importado…', actualizado: ahora(), confirmado: false, ...extra,
});

const entrada = (uid, id, accion = 'edicion', extra = {}) => ({
  id, ts: ahora(), accion, productoId: 'cel-samsung-galaxy-a07-128-gb', producto: 'Samsung Galaxy A07 128 GB',
  autorUid: uid, autorNombre: 'Admin', cambios: [{ campo: 'Precio de contado', antes: '$3,499', despues: '$3,399' }], ...extra,
});

/** The multi-path write of `FuenteFirebaseCatalogo.publicar`. */
function publicacion(uid, productos, version, extraMeta = {}, id = pushId()) {
  const total = Object.keys(productos).length;
  return {
    [`${PUB}/productos`]: total ? productos : null,
    [`${PUB}/meta`]: { esquema: 1, version, publicado: ahora(), totalProductos: total, publicacionId: id, ...extraMeta },
    [`${ADM}/publicaciones/${id}`]: { ts: ahora(), version, total, autorUid: uid },
    [`${ADM}/historial/${id}`]: entrada(uid, id, 'publicacion', { productoId: null, producto: null }),
  };
}

const unProducto = () => ({ 'cel-samsung-galaxy-a07-128-gb': structuredClone(catalogoReal.productos['cel-samsung-galaxy-a07-128-gb']) });

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-catalogo-comercial',
    database: { rules: readFileSync(new URL('reglas-emulador.json', import.meta.url), 'utf8'), host: '127.0.0.1', port: 9000 },
  });
});

after(async () => { await env?.cleanup(); });

beforeEach(async () => {
  await env.clearDatabase();
  await env.withSecurityRulesDisabled(async (ctx) => {
    await ctx.database().ref().set({
      ca_accesos: accesos,
      ca_clientes: { c1: { id: 'c1', _rev: 1, nombre: 'Cliente privado', telefono: '5550000000' } },
      ca_app_updates: { android: { version: '1.0' } },
      ca_users: { u1: { id: 'admin', nombre: 'Admin', username: 'admin', rol: 'admin', _rev: 1 } },
      [PUB]: { meta: { esquema: 1, version: 1, publicado: 1, totalProductos: 1, publicacionId: '-Nprevio' }, productos: unProducto() },
      [ADM]: {
        borradores: { 'cel-samsung-galaxy-a07-128-gb': borrador() },
        historial: { '-Nprevio': entrada('admin', '-Nprevio') },
        publicaciones: { '-Nprevio': { ts: 1, version: 1, total: 1, autorUid: 'admin' } },
        ajustes: { ocultarAgotados: true },
      },
    });
  });
});

describe('reglas existentes de producción sin cambios', () => {
  test('la raíz sigue cerrada y solo ca_app_updates/android es público', async () => {
    await assertFails(db(null).ref().get());
    await assertFails(db('admin').ref().get());
    await assertSucceeds(db(null).ref('ca_app_updates/android').get());
    await assertFails(db(null).ref('ca_users').get());
  });

  test('clientes: asesor y admin activos leen; visitante e inactivo no', async () => {
    await assertSucceeds(db('asesor').ref('ca_clientes').get());
    await assertSucceeds(db('admin').ref('ca_clientes').get());
    await assertFails(db('inactivo').ref('ca_clientes').get());
    await assertFails(db(null).ref('ca_clientes').get());
  });

  test('catálogo interno: igual que antes y separado del comercial', async () => {
    await assertSucceeds(db('asesor').ref('ca_catalogo_productos').get());
    await assertFails(db(null).ref('ca_catalogo_productos').get());
    await assertFails(db('asesor').ref('ca_catalogo_productos/x').set({ a: 1 }));
    await assertSucceeds(db('admin').ref('ca_catalogo_productos/x').set({ a: 1 }));
  });

  test('cada usuario lee su propio acceso y solo el admin lee todos', async () => {
    await assertSucceeds(db('asesor').ref('ca_accesos/asesor').get());
    await assertFails(db('asesor').ref('ca_accesos').get());
    await assertSucceeds(db('admin').ref('ca_accesos').get());
  });
});

describe('visitante (sin sesión)', () => {
  test('lee solo el nodo público', async () => {
    await assertSucceeds(db(null).ref(PUB).get());
    await assertSucceeds(db(null).ref(`${PUB}/productos`).get());
    await assertFails(db(null).ref().get());
    await assertFails(db(null).ref(ADM).get());
    await assertFails(db(null).ref(`${ADM}/borradores`).get());
    await assertFails(db(null).ref(`${ADM}/historial`).get());
    await assertFails(db(null).ref('ca_clientes').get());
    await assertFails(db(null).ref('ca_accesos').get());
  });

  test('no escribe nada', async () => {
    await assertFails(db(null).ref(`${PUB}/productos/cel-samsung-galaxy-a07-128-gb/precioContado`).set(1));
    await assertFails(db(null).ref(PUB).remove());
    await assertFails(db(null).ref().update(publicacion('nadie', unProducto(), 2)));
  });
});

for (const quien of ['asesor', 'inactivo']) {
  describe(`${quien === 'asesor' ? 'asesor' : 'admin inactivo'}`, () => {
    test('no lee borradores, historial ni ajustes', async () => {
      await assertFails(db(quien).ref(ADM).get());
      await assertFails(db(quien).ref(`${ADM}/borradores`).get());
      await assertFails(db(quien).ref(`${ADM}/historial`).get());
      await assertFails(db(quien).ref(`${ADM}/ajustes`).get());
      await assertSucceeds(db(quien).ref(PUB).get());
    });

    test('no guarda, no publica, no borra', async () => {
      const id = pushId();
      await assertFails(db(quien).ref().update({
        [`${ADM}/borradores/cel-samsung-galaxy-a07-128-gb`]: borrador({ precioContado: 3299 }),
        [`${ADM}/historial/${id}`]: entrada(quien, id),
      }));
      await assertFails(db(quien).ref().update(publicacion(quien, unProducto(), 2)));
      await assertFails(db(quien).ref(`${ADM}/ajustes`).set({ ocultarAgotados: false }));
      await assertFails(db(quien).ref(`${ADM}/borradores/cel-samsung-galaxy-a07-128-gb`).remove());
    });
  });
}

describe('admin activo', () => {
  test('lee todo el catálogo comercial', async () => {
    await assertSucceeds(db('admin').ref(ADM).get());
    await assertSucceeds(db('admin').ref(PUB).get());
  });

  test('guarda un borrador con su entrada de historial (como CatalogoComercialStore.guardar)', async () => {
    const id = pushId();
    await assertSucceeds(db('admin').ref().update({
      [`${ADM}/borradores/cel-samsung-galaxy-a07-128-gb`]: borrador({ precioContado: 3299, confirmado: true }),
      [`${ADM}/historial/${id}`]: entrada('admin', id),
    }));
  });

  test('borradores: plazo pendiente (sin semanas) y elimina con historial', async () => {
    const id = pushId();
    await assertSucceeds(db('admin').ref().update({
      [`${ADM}/borradores/mot-bds-thunder-190`]: borrador({
        id: 'mot-bds-thunder-190', categoria: 'motos', marca: 'BDS', modelo: 'Thunder 190', precioContado: 23999,
        oferta: { activa: false }, engancheManual: 810, pagoSemanalManual: 463,
      }),
      [`${ADM}/historial/${id}`]: entrada('admin', id, 'alta'),
    }));
    const id2 = pushId();
    await assertSucceeds(db('admin').ref().update({
      [`${ADM}/borradores/mot-bds-thunder-190`]: null,
      [`${ADM}/historial/${id2}`]: entrada('admin', id2, 'baja'),
    }));
  });

  test('guarda ajustes', async () => {
    const id = pushId();
    await assertSucceeds(db('admin').ref().update({
      [`${ADM}/ajustes`]: { ocultarAgotados: false },
      [`${ADM}/historial/${id}`]: entrada('admin', id, 'ajustes'),
    }));
    await assertFails(db('admin').ref(`${ADM}/ajustes`).set({ ocultarAgotados: false, otro: 1 }));
  });

  test('publica el catálogo real completo de forma atómica', async () => {
    await assertSucceeds(db('admin').ref().update(publicacion('admin', catalogoReal.productos, 2)));
    const snap = await db(null).ref(`${PUB}/productos`).get();
    assert.equal(Object.keys(snap.val()).length, 31);
    const meta = (await db(null).ref(`${PUB}/meta`).get()).val();
    assert.equal(meta.version, 2);
    assert.equal(meta.totalProductos, 31);
  });

  test('una publicación con un producto inválido no escribe nada', async () => {
    const productos = structuredClone(catalogoReal.productos);
    productos['cel-samsung-galaxy-a17-128-gb'].financiamiento.enganche = 401;
    await assertFails(db('admin').ref().update(publicacion('admin', productos, 2)));
    const meta = (await db(null).ref(`${PUB}/meta`).get()).val();
    assert.equal(meta.version, 1, 'meta sin cambios');
    assert.equal(Object.keys((await db(null).ref(`${PUB}/productos`).get()).val()).length, 1, 'productos sin cambios');
    assert.equal((await db('admin').ref(`${ADM}/publicaciones`).get()).numChildren(), 1, 'sin registro de publicación');
  });

  test('vaciar el catálogo publica cero productos', async () => {
    await assertSucceeds(db('admin').ref().update(publicacion('admin', {}, 2)));
  });
});

describe('historial y publicaciones son de solo alta', () => {
  for (const quien of ['admin', 'admin2']) {
    test(`${quien}: no modifica ni elimina entradas existentes`, async () => {
      await assertFails(db(quien).ref(`${ADM}/historial/-Nprevio/autorNombre`).set('Otro'));
      await assertFails(db(quien).ref(`${ADM}/historial/-Nprevio`).set(entrada(quien, '-Nprevio')));
      await assertFails(db(quien).ref(`${ADM}/historial/-Nprevio`).remove());
      await assertFails(db(quien).ref(`${ADM}/publicaciones/-Nprevio`).remove());
      await assertFails(db(quien).ref(`${ADM}/publicaciones/-Nprevio/version`).set(9));
    });

    test(`${quien}: no borra los nodos superiores`, async () => {
      await assertFails(db(quien).ref(`${ADM}/historial`).remove());
      await assertFails(db(quien).ref(`${ADM}/publicaciones`).remove());
      await assertFails(db(quien).ref(`${ADM}/borradores`).remove());
      await assertFails(db(quien).ref(ADM).remove());
      await assertFails(db(quien).ref(PUB).remove());
      await assertFails(db(quien).ref().remove());
      await assertFails(db(quien).ref().update({ [`${ADM}/historial`]: null, [`${ADM}/borradores/x`]: null }));
      await assertFails(db(quien).ref().update({ [`${ADM}/historial/-Nprevio`]: null, [`${PUB}/meta/version`]: 2 }));
    });
  }

  test('una entrada nueva debe llevar al autor autenticado', async () => {
    const id = pushId();
    await assertFails(db('admin').ref(`${ADM}/historial/${id}`).set(entrada('admin2', id)));
    await assertSucceeds(db('admin').ref(`${ADM}/historial/${id}`).set(entrada('admin', id)));
  });

  test('un registro de publicación debe coincidir con la nueva versión publicada', async () => {
    const id = pushId();
    await assertFails(db('admin').ref().update({
      [`${ADM}/publicaciones/${id}`]: { ts: ahora(), version: 1, total: 1, autorUid: 'admin' },
      [`${ADM}/historial/${id}`]: entrada('admin', id, 'publicacion'),
    }));
  });
});

describe('nodo público: solo datos comerciales válidos', () => {
  const conCambio = (cambiar) => {
    const productos = unProducto();
    cambiar(productos['cel-samsung-galaxy-a07-128-gb'], productos);
    return publicacion('admin', productos, 2);
  };

  test('rechaza campos privados', async () => {
    for (const campo of ['notasInternas', 'visible', 'confirmado', 'idWebActual', 'galeria']) {
      await assertFails(db('admin').ref().update(conCambio((p) => { p[campo] = campo === 'visible' ? true : 'x'; })), campo);
    }
    await assertSucceeds(db('admin').ref().update(conCambio(() => {})));
  });

  test('rechaza importes no enteros y descuentos o financiamiento incongruentes', async () => {
    const casos = {
      'precio decimal': (p) => { p.precioContado = 3399.5; },
      'descuento incongruente': (p) => { p.oferta.descuentoPorcentaje = 10; },
      'precio anterior menor': (p) => { p.oferta.precioAnterior = 3000; },
      'enganche fuera de fórmula': (p) => { p.financiamiento.enganche = 273; },
      'semanal fuera de fórmula': (p) => { p.financiamiento.pagoSemanal = 160; },
      'celular a 26 semanas': (p) => { p.financiamiento.semanas = 26; },
      'celular sin financiamiento': (p) => { delete p.financiamiento; },
      'celular marcado manual': (p) => { p.financiamiento.calculado = false; },
      'imagen no https': (p) => { p.imagenURL = 'assets/x.webp'; },
      'nombre distinto': (p) => { p.nombre = 'Otro'; },
      'prefijo de otra categoría': (p) => { p.categoria = 'pantallas'; delete p.financiamiento; },
      'id distinto a la clave': (p) => { p.id = 'cel-otro'; },
    };
    for (const [nombre, cambiar] of Object.entries(casos)) {
      await assertFails(db('admin').ref().update(conCambio(cambiar)), nombre);
    }
    // Control: the same publication without the change is accepted.
    await assertSucceeds(db('admin').ref().update(conCambio(() => {})));
  });

  test('acepta el redondeo de descuentos del esquema (bici 12.5 % → 13 %)', async () => {
    const productos = { 'bic-kiwo-sh801': structuredClone(catalogoReal.productos['bic-kiwo-sh801']) };
    assert.equal(productos['bic-kiwo-sh801'].oferta.descuentoPorcentaje, 13);
    await assertSucceeds(db('admin').ref().update(publicacion('admin', productos, 2)));
  });

  test('rechaza metadatos incongruentes y rutas no permitidas', async () => {
    await assertFails(db('admin').ref().update(publicacion('admin', unProducto(), 1)), 'versión repetida');
    await assertFails(db('admin').ref().update(publicacion('admin', unProducto(), 3)), 'versión salteada');
    await assertFails(db('admin').ref().update(publicacion('admin', unProducto(), 2, { esquema: 2 })), 'esquema');
    await assertFails(db('admin').ref(`${PUB}/extra`).set({ a: 1 }), 'ruta pública no permitida');
    await assertFails(db('admin').ref(`${ADM}/extra`).set({ a: 1 }), 'ruta admin no permitida');
    await assertFails(db('admin').ref(`${PUB}/productos/cel-samsung-galaxy-a07-128-gb/precioContado`).set(3299), 'cambio suelto sin nueva versión');
  });
});

describe('el catálogo público solo cambia con una publicación registrada', () => {
  test('nadie, ni un admin, elimina productos públicos o metadatos sueltos', async () => {
    for (const quien of ['admin', 'admin2']) {
      await assertFails(db(quien).ref(`${PUB}/productos`).remove(), 'todos los productos');
      await assertFails(db(quien).ref(`${PUB}/productos/cel-samsung-galaxy-a07-128-gb`).remove(), 'un producto');
      await assertFails(db(quien).ref(`${PUB}/productos/cel-samsung-galaxy-a07-128-gb/oferta`).remove(), 'un campo');
      await assertFails(db(quien).ref(`${PUB}/meta`).remove(), 'meta');
      await assertFails(db(quien).ref(`${PUB}/meta/version`).remove(), 'meta.version');
      await assertFails(db(quien).ref(PUB).remove(), 'nodo público');
      await assertFails(db(quien).ref().update({ [`${PUB}/productos`]: null, [`${PUB}/meta`]: null }), 'multipath');
    }
    const snap = (await db(null).ref(PUB).get()).val();
    assert.equal(Object.keys(snap.productos).length, 1);
    assert.equal(snap.meta.version, 1);
  });

  test('no se modifica el catálogo sin crear el registro de publicación', async () => {
    const productos = unProducto();
    productos['cel-samsung-galaxy-a07-128-gb'].precioContado = 3299;
    productos['cel-samsung-galaxy-a07-128-gb'].financiamiento.enganche = 264;
    productos['cel-samsung-galaxy-a07-128-gb'].financiamiento.pagoSemanal = 155;
    productos['cel-samsung-galaxy-a07-128-gb'].oferta.descuentoPorcentaje = 6;
    const completa = publicacion('admin', productos, 2);
    const id = completa[`${PUB}/meta`].publicacionId;

    const sinRegistro = { ...completa };
    delete sinRegistro[`${ADM}/publicaciones/${id}`];
    await assertFails(db('admin').ref().update(sinRegistro), 'sin registro de publicación');

    const sinHistorial = { ...completa };
    delete sinHistorial[`${ADM}/historial/${id}`];
    await assertFails(db('admin').ref().update(sinHistorial), 'sin entrada de historial');

    const soloProductos = { [`${PUB}/productos`]: productos };
    await assertFails(db('admin').ref().update(soloProductos), 'solo productos');

    const sinMeta = { ...completa };
    delete sinMeta[`${PUB}/meta`];
    await assertFails(db('admin').ref().update(sinMeta), 'sin meta');

    const otroId = { ...completa, [`${PUB}/meta`]: { ...completa[`${PUB}/meta`], publicacionId: '-Notro' } };
    await assertFails(db('admin').ref().update(otroId), 'meta apunta a otro registro');

    await assertFails(db('admin').ref().update(publicacion('admin', productos, 2, {}, '-Nprevio')), 'reutiliza un registro existente');

    const soloMeta = { [`${PUB}/meta`]: completa[`${PUB}/meta`], [`${ADM}/publicaciones/${id}`]: completa[`${ADM}/publicaciones/${id}`], [`${ADM}/historial/${id}`]: completa[`${ADM}/historial/${id}`] };
    await assertSucceeds(db('admin').ref().update(soloMeta), 'control: cambiar meta con su registro sí se permite');

    const snap = (await db(null).ref(`${PUB}/productos/cel-samsung-galaxy-a07-128-gb/precioContado`).get()).val();
    assert.equal(snap, 3399, 'el precio público no cambió sin publicación');
  });

  test('la eliminación legítima mediante publicación atómica sí funciona', async () => {
    await assertSucceeds(db('admin').ref().update(publicacion('admin', catalogoReal.productos, 2)));
    const sinUno = structuredClone(catalogoReal.productos);
    delete sinUno['mot-bds-thunder-190'];
    delete sinUno['cel-oppo-a6c-128-gb'];
    const pub = publicacion('admin', sinUno, 3);
    await assertSucceeds(db('admin').ref().update(pub));
    const productos = (await db(null).ref(`${PUB}/productos`).get()).val();
    assert.equal(Object.keys(productos).length, 29);
    assert.equal(productos['mot-bds-thunder-190'], undefined);
    const meta = (await db(null).ref(`${PUB}/meta`).get()).val();
    assert.equal(meta.version, 3);
    assert.equal(meta.publicacionId, pub[`${PUB}/meta`].publicacionId);
    assert.ok((await db('admin').ref(`${ADM}/publicaciones/${meta.publicacionId}`).get()).exists());
    assert.ok((await db('admin').ref(`${ADM}/historial/${meta.publicacionId}`).get()).exists());

    await assertSucceeds(db('admin').ref().update(publicacion('admin', {}, 4)), 'retirar todos los productos con publicación');
    assert.equal((await db(null).ref(`${PUB}/productos`).get()).exists(), false);
    assert.equal((await db(null).ref(`${PUB}/meta/version`).get()).val(), 4, 'meta permanece');
  });

  test('asesor e inactivo tampoco publican aunque registren la publicación', async () => {
    for (const quien of ['asesor', 'inactivo']) {
      await assertFails(db(quien).ref().update(publicacion(quien, {}, 2)));
      await assertFails(db(quien).ref(`${PUB}/productos`).remove());
    }
  });
});

describe('ejemplo para el catálogo web', () => {
  test('ejemplo-publico.json es una publicación válida y un visitante la lee tal cual', async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await ctx.database().ref().update({ [PUB]: null, [`${ADM}/publicaciones`]: null });
    });
    const id = ejemploPublico.meta.publicacionId;
    await assertSucceeds(db('admin').ref().update({
      [`${PUB}/productos`]: ejemploPublico.productos,
      [`${PUB}/meta`]: { ...ejemploPublico.meta, publicado: ahora() },
      [`${ADM}/publicaciones/${id}`]: { ts: ahora(), version: 1, total: 31, autorUid: 'admin' },
      [`${ADM}/historial/${id}`]: entrada('admin', id, 'publicacion'),
    }));
    const leido = (await db(null).ref(PUB).get()).val();
    assert.deepEqual(leido.productos, ejemploPublico.productos);
    assert.equal(leido.meta.totalProductos, Object.keys(leido.productos).length);
    const texto = JSON.stringify(leido);
    for (const privado of ['notasInternas', 'confirmado', 'visible', 'autorUid', 'assets/', 'Importado']) {
      assert.ok(!texto.includes(privado), privado);
    }
  });
});

// ---------------------------------------------------------------------------------------------
// Incremental addition of 14 products (Recursos/CatalogoComercialAlta14). The published rules
// accept `tab-` ids in "otros" since Dec 2026.
const alta14 = JSON.parse(readFileSync(new URL('../../../Recursos/CatalogoComercialAlta14/catalogo_14_articulos.json', import.meta.url)));
/** What PublicacionComercial.publico writes: the name is always "marca modelo". */
const comoApp = (p) => ({ ...structuredClone(p), nombre: p.marca ? `${p.marca} ${p.modelo}` : p.modelo });
const altasApp = Object.fromEntries(Object.entries(alta14.productos).map(([id, p]) => [id, comoApp(p)]));
const deContado = Object.fromEntries(Object.entries(altasApp).filter(([id]) => id.startsWith('otr-')));
const tablets = Object.fromEntries(Object.entries(altasApp).filter(([id]) => id.startsWith('tab-')));

describe('alta de 14 artículos (reglas vigentes con tablets)', () => {
  test('el archivo trae 11 de contado y 3 tablets con la fórmula de 52 semanas', () => {
    assert.equal(Object.keys(deContado).length, 11);
    assert.equal(Object.keys(tablets).length, 3);
    for (const p of Object.values(deContado)) assert.equal(p.financiamiento, undefined, p.id);
    for (const p of Object.values(tablets)) {
      assert.deepEqual(p.financiamiento, {
        semanas: 52, enganche: Math.floor((p.precioContado * 8 + 50) / 100),
        pagoSemanal: Math.floor((p.precioContado * 3 + 32) / 64), calculado: false,
      }, p.id);
      assert.equal(p.categoria, 'otros');
    }
  });

  test('borradores de contado y de tablets se guardan con historial; asesor e inactivo no', async () => {
    const tablet = borrador({
      id: 'tab-tcl-11-fe', categoria: 'otros', marca: 'TCL', modelo: '11 FE', descripcion: '', precioContado: 5199,
      oferta: { activa: true, precioAnterior: 5799 }, semanasManual: 52, engancheManual: 416, pagoSemanalManual: 244, orden: 14,
    });
    const contado = borrador({
      id: 'otr-rca-rc-1025', categoria: 'otros', marca: 'RCA', modelo: 'RC-1025', descripcion: 'Palomitera', precioContado: 599,
      oferta: { activa: false }, orden: 3,
    });
    for (const quien of ['asesor', 'inactivo']) {
      const id = pushId();
      await assertFails(db(quien).ref().update({ [`${ADM}/borradores/tab-tcl-11-fe`]: tablet, [`${ADM}/historial/${id}`]: entrada(quien, id, 'importacion') }));
    }
    for (const p of [tablet, contado]) {
      const id = pushId();
      await assertSucceeds(db('admin').ref().update({
        [`${ADM}/borradores/${p.id}`]: p,
        [`${ADM}/historial/${id}`]: entrada('admin', id, 'importacion', { productoId: p.id }),
      }));
    }
    // The previous history and publication records are still there.
    assert.ok((await db('admin').ref(`${ADM}/historial/-Nprevio`).get()).exists());
    assert.ok((await db('admin').ref(`${ADM}/publicaciones/-Nprevio`).get()).exists());
  });

  test('publica los 31 actuales + 11 de contado (42) de forma atómica, sin datos privados', async () => {
    const productos = { ...structuredClone(catalogoReal.productos), ...deContado };
    assert.equal(Object.keys(productos).length, 42);
    const pub = publicacion('admin', productos, 2);
    await assertSucceeds(db('admin').ref().update(pub));
    const leido = (await db(null).ref(PUB).get()).val();
    assert.equal(Object.keys(leido.productos).length, 42);
    assert.equal(leido.meta.totalProductos, 42);
    assert.equal(leido.meta.publicacionId, pub[`${PUB}/meta`].publicacionId);
    assert.equal(leido.productos['otr-oster-bvstdcs51b-013'].financiamiento, undefined);
    assert.equal(leido.productos['otr-oster-bvstdcs51b-013'].imagenURL, '');
    const texto = JSON.stringify(leido);
    for (const privado of ['notasInternas', 'confirmado', 'visible', 'autorUid', 'assets/', 'features']) assert.ok(!texto.includes(privado), privado);
    // Withdrawing one of the new items is a normal atomic publication.
    delete productos['otr-rca-rc-1025'];
    await assertSucceeds(db('admin').ref().update(publicacion('admin', productos, 3)));
    assert.equal(Object.keys((await db(null).ref(`${PUB}/productos`).get()).val()).length, 41);
  });

  test('el nombre comercial del archivo (no «marca modelo») sería rechazado: la app publica marca + modelo', async () => {
    const productos = { 'otr-oster-bvstdcs51b-013': structuredClone(alta14.productos['otr-oster-bvstdcs51b-013']) };
    assert.equal(productos['otr-oster-bvstdcs51b-013'].nombre, 'Cafetera Oster BVSTDCS51B-013');
    await assertFails(db('admin').ref().update(publicacion('admin', productos, 2)));
    await assertSucceeds(db('admin').ref().update(publicacion('admin', { 'otr-oster-bvstdcs51b-013': altasApp['otr-oster-bvstdcs51b-013'] }, 2)));
  });

  test('las tablets tab- se publican (45) y el prefijo sigue ligado a otros', async () => {
    const todos = { ...structuredClone(catalogoReal.productos), ...altasApp };
    assert.equal(Object.keys(todos).length, 45);
    {
      await assertSucceeds(db('admin').ref().update(publicacion('admin', todos, 2)));
      assert.equal(Object.keys((await db(null).ref(`${PUB}/productos`).get()).val()).length, 45);
      // An older app version republishes the tablets from their drafts (manual 52-week quote): accepted.
      await assertSucceeds(db('admin').ref().update(publicacion('admin', structuredClone(todos), 3)), 'versión anterior');
      // A publication without the tablets is a legitimate withdrawal for the rules, so the protection
      // against withdrawing them by accident has to live in the app (retirosNoIntencionales).
      const sinTablets = Object.fromEntries(Object.entries(todos).filter(([id]) => !id.startsWith('tab-')));
      await assertSucceeds(db('admin').ref().update(publicacion('admin', sinTablets, 4)), 'retiro legítimo');
      assert.equal(Object.keys((await db(null).ref(`${PUB}/productos`).get()).val()).length, 42);
      await assertSucceeds(db('admin').ref().update(publicacion('admin', structuredClone(todos), 5)), 'volver a publicarlas');
      const enPantallas = { 'tab-x': { ...structuredClone(tablets['tab-tcl-11-fe']), id: 'tab-x', categoria: 'pantallas' } };
      await assertFails(db('admin').ref().update(publicacion('admin', enPantallas, 6)), 'tab- fuera de otros');
      const tabletComoCelular = { 'tab-y': { ...structuredClone(tablets['tab-tcl-11-fe']), id: 'tab-y', categoria: 'celulares' } };
      await assertFails(db('admin').ref().update(publicacion('admin', tabletComoCelular, 6)), 'tab- como celular');
      const mal = structuredClone(tablets);
      mal['tab-tcl-11-fe'].financiamiento.calculado = true;
      await assertFails(db('admin').ref().update(publicacion('admin', mal, 6)), 'calculado:true solo en celulares');
    }
  });
});

// ---------------------------------------------------------------------------------------------
// Tiered weekly formula (cell phones, tablets and TVs at 52 weeks). `npm test` runs it against the
// published rules; `npm run test:formulas` against the proposal that also accepts the tiered
// formula for cell phones (VARIANTE_FORMULAS=1). Not published anywhere.
const VARIANTE_FORMULAS = process.env.VARIANTE_FORMULAS === '1';
const enganche = (p) => Math.floor((p * 8 + 50) / 100);
const semanal = (p) => Math.floor((p * (p <= 8000 ? 591 : 545) + 5000) / 10000);
const semanalAnterior = (p) => Math.floor((p * 3 + 32) / 64);
const usaFormula = (p) => p.categoria === 'celulares' || p.categoria === 'pantallas' || (p.categoria === 'otros' && p.id.startsWith('tab-'));
/** What the app publishes after «Actualizar fórmulas». */
const conFormulaNueva = (p) => usaFormula(p)
  ? { ...structuredClone(p), financiamiento: { semanas: 52, enganche: enganche(p.precioContado), pagoSemanal: semanal(p.precioContado), calculado: p.categoria === 'celulares' } }
  : structuredClone(p);
const cuarentaYCinco = () => ({ ...structuredClone(catalogoReal.productos), ...structuredClone(altasApp) });
const celularA = (precio, pago, eng = enganche(precio)) => ({
  'cel-prueba': { id: 'cel-prueba', categoria: 'celulares', marca: 'Marca', modelo: 'Prueba', nombre: 'Marca Prueba', descripcion: '',
    precioContado: precio, financiamiento: { semanas: 52, enganche: eng, pagoSemanal: pago, calculado: true },
    disponibilidad: 'disponible', imagenURL: '', orden: 1 },
});

describe(`fórmula escalonada (${VARIANTE_FORMULAS ? 'reglas propuestas' : 'reglas vigentes'})`, () => {
  test('ejemplos obligatorios y límite de $8,000 (misma aritmética entera que la app)', () => {
    const ejemplos = [[3399, 272, 201], [4999, 400, 295], [9499, 760, 518], [11499, 920, 627], [8499, 680, 463], [14499, 1160, 790],
      [7999, 640, 473], [10499, 840, 572], [11299, 904, 616], [4199, 336, 248], [5199, 416, 307], [4299, 344, 254],
      [5999, 480, 355], [6999, 560, 414], [8999, 720, 490], [8000, 640, 473], [8001, 640, 436]];
    for (const [p, e, w] of ejemplos) {
      assert.equal(enganche(p), e, `enganche ${p}`);
      assert.equal(semanal(p), w, `semanal ${p}`);
    }
  });

  test('tablets y pantallas con la fórmula nueva (calculado:false) se publican con las reglas vigentes', async () => {
    const todos = cuarentaYCinco();
    for (const [id, p] of Object.entries(todos)) if (p.categoria !== 'celulares') todos[id] = conFormulaNueva(p);
    assert.equal(todos['pan-hisense-43a60sv'].financiamiento.pagoSemanal, 254);
    assert.equal(todos['tab-tcl-11-fe'].financiamiento.pagoSemanal, 307);
    await assertSucceeds(db('admin').ref().update(publicacion('admin', todos, 2)));
    assert.equal(Object.keys((await db(null).ref(`${PUB}/productos`).get()).val()).length, 45);
  });

  test(VARIANTE_FORMULAS ? 'los 45 con la fórmula nueva se publican de forma atómica'
                         : 'un solo celular con la fórmula nueva hace fallar toda la publicación (la app la bloquea antes)', async () => {
    const todos = Object.fromEntries(Object.entries(cuarentaYCinco()).map(([id, p]) => [id, conFormulaNueva(p)]));
    assert.equal(todos['cel-samsung-galaxy-a07-128-gb'].financiamiento.pagoSemanal, 201);
    if (VARIANTE_FORMULAS) {
      await assertSucceeds(db('admin').ref().update(publicacion('admin', todos, 2)));
      const leido = (await db(null).ref(PUB).get()).val();
      assert.equal(Object.keys(leido.productos).length, 45);
      assert.equal(leido.productos['cel-apple-iphone-15-128-gb'].financiamiento.pagoSemanal, 616);
      assert.equal(leido.productos['mot-bds-thunder-190'].financiamiento, undefined, 'motos sin cambios');
    } else {
      const soloUno = cuarentaYCinco();
      soloUno['cel-samsung-galaxy-a07-128-gb'] = todos['cel-samsung-galaxy-a07-128-gb'];
      await assertFails(db('admin').ref().update(publicacion('admin', soloUno, 2)));
      await assertFails(db('admin').ref().update(publicacion('admin', todos, 2)));
      const snap = (await db(null).ref(PUB).get()).val();
      assert.equal(snap.meta.version, 1, 'nada cambió');
      assert.equal((await db('admin').ref(`${ADM}/publicaciones`).get()).numChildren(), 1, 'sin registro huérfano');
    }
  });

  test('la fórmula anterior sigue aceptándose (lo publicado hoy, la compilación anterior y la reversión)', async () => {
    await assertSucceeds(db('admin').ref().update(publicacion('admin', cuarentaYCinco(), 2)));
    await assertSucceeds(db('admin').ref().update(publicacion('admin', celularA(3399, semanalAnterior(3399)), 3)));
  });

  test('límites y valores incorrectos en celulares', async () => {
    const aceptar = VARIANTE_FORMULAS ? assertSucceeds : assertFails;
    let v = 2;
    for (const [precio, pago] of [[7999, 473], [8000, 473], [8001, 436], [3399, 201], [14499, 790]]) {
      await aceptar(db('admin').ref().update(publicacion('admin', celularA(precio, pago), v)), `${precio} → ${pago}`);
      if (VARIANTE_FORMULAS) v++;
    }
    // Never accepted: the wrong factor on each side of $8,000, off-by-one amounts, other enganche or term.
    const casos = [[8000, 436], [8001, 473], [7999, 436], [3399, 202], [3399, 200], [14499, 791]];
    for (const [precio, pago] of casos) {
      await assertFails(db('admin').ref().update(publicacion('admin', celularA(precio, pago), v)), `${precio} → ${pago}`);
    }
    await assertFails(db('admin').ref().update(publicacion('admin', celularA(3399, 201, 273), v)), 'enganche');
    const a26 = celularA(3399, 201);
    a26['cel-prueba'].financiamiento.semanas = 26;
    await assertFails(db('admin').ref().update(publicacion('admin', a26, v)), '26 semanas');
    const manual = celularA(3399, 201);
    manual['cel-prueba'].financiamiento.calculado = false;
    await assertFails(db('admin').ref().update(publicacion('admin', manual, v)), 'celular manual');
  });

  test('motos, bicis y artículos de contado conservan sus reglas', async () => {
    const productos = {
      'mot-x': { id: 'mot-x', categoria: 'motos', marca: 'BDS', modelo: 'Thunder', nombre: 'BDS Thunder', descripcion: '', precioContado: 23999,
        financiamiento: { semanas: 125, enganche: 810, pagoSemanal: 463, calculado: false }, disponibilidad: 'disponible', imagenURL: '', orden: 1 },
      'bic-x': { id: 'bic-x', categoria: 'bicis', marca: 'Kiwo', modelo: 'SH801', nombre: 'Kiwo SH801', descripcion: '', precioContado: 6999,
        financiamiento: { semanas: 52, enganche: 800, pagoSemanal: 409, calculado: false }, disponibilidad: 'disponible', imagenURL: '', orden: 2 },
      ...deContado,
    };
    await assertSucceeds(db('admin').ref().update(publicacion('admin', productos, 2)));
    const malo = structuredClone(productos);
    malo['mot-x'].financiamiento.calculado = true;
    await assertFails(db('admin').ref().update(publicacion('admin', malo, 3)), 'calculado:true solo en celulares');
  });
});
