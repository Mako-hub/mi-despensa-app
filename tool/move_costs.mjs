// Pasa los precios que hoy están en la ficha de cada producto y en el historial
// a itemCosts y logCosts, que solo leen el dueño y el encargado.
//
//   node tool/move_costs.mjs <proyecto>            muestra qué haría
//   node tool/move_costs.mjs <proyecto> --apply    lo hace
//
// Usa el token de GOOGLE_TOKEN, o el emulador si existe FIRESTORE_EMULATOR_HOST.
// Se puede repetir: no pisa precios que ya estén en el lugar nuevo.
import { pathToFileURL } from 'node:url';

const ITEM_FIELDS = ['averageCostPrice', 'lastPurchasePrice'];
const LOG_FIELDS = ['unitCost', 'estimatedLoss', 'purchasePrice'];

const pick = (fields = {}, names) =>
  Object.fromEntries(names.filter((n) => n in fields).map((n) => [n, fields[n]]));
const hasValue = (fields) => Object.values(fields).some((v) => !('nullValue' in v));

export async function moveCosts(project, { apply = false } = {}) {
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
  const list = async (collection) => {
    const found = [];
    let page = '';
    do {
      const result = await call(`${root}/${collection}?pageSize=300&pageToken=${encodeURIComponent(page)}`);
      found.push(...(result.documents ?? []));
      page = result.nextPageToken ?? '';
    } while (page);
    return found;
  };

  /** Copia y borrado van juntos: o quedan los dos o ninguno. */
  const move = async (source, target, costs, fieldPaths, exists) => {
    const writes = [{
      update: { name: source.name },
      updateMask: { fieldPaths },
      // Si alguien lo cambió recién, falla en vez de perder ese cambio.
      currentDocument: { updateTime: source.updateTime },
    }];
    if (!exists && hasValue(costs)) {
      writes.unshift({ update: { name: target, fields: costs }, currentDocument: { exists: false } });
    }
    if (apply) await call(`${root}:commit`, { writes });
  };

  const total = { items: 0, logs: 0, skipped: 0 };
  const done = {};
  for (const venue of await list('restaurants')) {
    const id = venue.name.split('/').pop();
    const idsOf = async (name) =>
      new Set((await list(`restaurants/${id}/${name}`)).map((d) => d.name.split('/').pop()));
    const itemCosts = await idsOf('itemCosts');
    done[id] = await idsOf('logCosts');
    for (const item of await list(`restaurants/${id}/inventoryItems`)) {
      const costs = pick(item.fields, ITEM_FIELDS);
      if (!Object.keys(costs).length) continue;
      const itemId = item.name.split('/').pop();
      await move(item, `${root}/restaurants/${id}/itemCosts/${itemId}`, costs,
        Object.keys(costs), itemCosts.has(itemId));
      total.items++;
    }
  }
  for (const log of await list('activityLog')) {
    const costs = pick(log.fields?.details?.mapValue?.fields, LOG_FIELDS);
    if (!Object.keys(costs).length) continue;
    const venueId = log.fields.restaurantId?.stringValue;
    // Historial de un local borrado: no hay dónde pasarlo.
    if (!(venueId in done)) { total.skipped++; continue; }
    const logId = log.name.split('/').pop();
    await move(log, `${root}/restaurants/${venueId}/logCosts/${logId}`,
      { ...costs, timestamp: log.fields.timestamp },
      Object.keys(costs).map((name) => `details.${name}`), done[venueId].has(logId));
    total.logs++;
  }
  return total;
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? '').href) {
  const [project, flag] = process.argv.slice(2);
  if (!project) throw new Error('Uso: node tool/move_costs.mjs <proyecto> [--apply]');
  const apply = flag === '--apply';
  const { items, logs, skipped } = await moveCosts(project, { apply });
  console.log(`${apply ? 'Pasados' : 'Se pasarían'}: ${items} productos y ${logs} movimientos.`);
  if (skipped) console.log(`Sin tocar, de locales borrados: ${skipped} movimientos.`);
}
