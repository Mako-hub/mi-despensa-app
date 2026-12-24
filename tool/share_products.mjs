// Pasa los productos guardados en cada local al catálogo de su empresa, sin
// tocar el stock.
//
//   node tool/share_products.mjs <proyecto>            muestra qué haría
//   node tool/share_products.mjs <proyecto> --apply    lo hace
//
// No une los que se llaman igual en dos locales: los lista para decidir. Usa el
// token de GOOGLE_TOKEN, o el emulador si existe FIRESTORE_EMULATOR_HOST. Se
// puede repetir: los que ya están en la empresa no se pisan.
import { pathToFileURL } from 'node:url';

const MAX_WRITES = 400;

export async function shareProducts(project, { apply = false } = {}) {
  const emulator = process.env.FIRESTORE_EMULATOR_HOST;
  const token = emulator ? 'owner' : process.env.GOOGLE_TOKEN;
  if (!token) throw new Error('Falta GOOGLE_TOKEN');
  const root = `projects/${project}/databases/(default)/documents`;
  const api = `${emulator ? `http://${emulator}` : 'https://firestore.googleapis.com'}/v1/`;
  const call = async (path, body) => {
    const response = await fetch(api + path, {
      method: body ? 'POST' : 'GET',
      headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' },
      body: body && JSON.stringify(body),
    });
    if (!response.ok) throw new Error(`${response.status} ${await response.text()}`);
    return response.json();
  };
  const list = async (path) => {
    const found = [];
    let page = '';
    do {
      const result = await call(`${root}/${path}?pageSize=300&pageToken=${encodeURIComponent(page)}`);
      found.push(...(result.documents ?? []));
      page = result.nextPageToken ?? '';
    } while (page);
    return found;
  };
  const idOf = (document) => document.name.split('/').pop();

  const moves = [];
  const names = new Map();
  for (const venue of await list('restaurants')) {
    const company = venue.fields.companyId?.stringValue;
    if (!company) continue;
    const shared = `${root}/companies/${company}/products`;
    const taken = new Set((await list(`companies/${company}/products`)).map(idOf));
    const categories = new Map((await list(`restaurants/${idOf(venue)}/categories`))
      .map((c) => [idOf(c), c.fields.name]));
    for (const product of await list(`restaurants/${idOf(venue)}/products`)) {
      const key = `${company}/${product.fields.name?.stringValue?.trim().toLowerCase()}`;
      names.set(key, [...(names.get(key) ?? []), venue.fields.name?.stringValue]);
      const categoryName = categories.get(product.fields.categoryId?.stringValue);
      moves.push([
        ...(taken.has(idOf(product)) ? [] : [{
          update: {
            name: `${shared}/${idOf(product)}`,
            fields: { ...product.fields, ...(categoryName && { categoryName }) },
          },
          currentDocument: { exists: false },
        }]),
        { delete: product.name, currentDocument: { updateTime: product.updateTime } },
      ]);
    }
  }
  if (apply) {
    // Copia y borrado de cada producto van siempre en la misma operación.
    for (let i = 0; i < moves.length; i += MAX_WRITES / 2) {
      await call(`${root}:commit`, { writes: moves.slice(i, i + MAX_WRITES / 2).flat() });
    }
  }
  const repeated = [...names].filter(([, venues]) => venues.length > 1)
    .map(([key, venues]) => `${key.split('/').slice(1).join('/')}: ${venues.join(', ')}`);
  return { moved: moves.length, repeated };
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? '').href) {
  const [project, flag] = process.argv.slice(2);
  if (!project) throw new Error('Uso: node tool/share_products.mjs <proyecto> [--apply]');
  const apply = flag === '--apply';
  const { moved, repeated } = await shareProducts(project, { apply });
  console.log(`${apply ? 'Pasados' : 'Ensayo'}: ${moved} productos.`);
  for (const line of repeated) console.log(`Mismo nombre en dos locales: ${line}`);
}
