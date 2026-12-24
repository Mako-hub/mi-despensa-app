// Crea una empresa y pone adentro locales que ya existen, sin tocar su stock,
// precios ni historial.
//
//   node tool/create_company.mjs <proyecto>                    lista los locales
//   node tool/create_company.mjs <proyecto> plan.json          muestra qué haría
//   node tool/create_company.mjs <proyecto> plan.json --apply  lo hace
//
// plan.json: { "id": "...", "name": "...", "admins": ["correo"], "venues": ["id"] }
//
// Quien era dueño de un local y no figura en admins queda como gerente de ese
// local. Usa el token de GOOGLE_TOKEN, o el emulador si existe
// FIRESTORE_EMULATOR_HOST. Se puede repetir.
import { readFileSync } from 'node:fs';
import { pathToFileURL } from 'node:url';

const OWNER = 'UserRole.owner';
const MANAGER = 'UserRole.restaurantManager';
const text = (value) => ({ stringValue: value });
const texts = (values) => ({ arrayValue: { values: values.map(text) } });
const map = (fields) => ({ mapValue: { fields } });

function connect(project) {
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
  return { root, call, list };
}

const idOf = (document) => document.name.split('/').pop();

export async function listVenues(project) {
  const { list } = connect(project);
  const users = new Map((await list('users')).map((u) => [idOf(u), u.fields]));
  return (await list('restaurants')).map(({ name, fields }) => ({
    id: idOf({ name }),
    name: fields.name?.stringValue,
    company: fields.companyId?.stringValue ?? null,
    owner: users.get(fields.ownerId?.stringValue)?.email?.stringValue ?? null,
    people: fields.assignedUsers?.arrayValue?.values?.length ?? 0,
  }));
}

export async function createCompany(project, plan, { apply = false } = {}) {
  const { root, call, list } = connect(project);
  const users = await list('users');
  const admins = plan.admins.map((email) => {
    const user = users.find((u) =>
      u.fields.email?.stringValue?.toLowerCase() === email.toLowerCase());
    if (!user) throw new Error(`No hay una cuenta con el correo ${email}`);
    return user;
  });
  if (!admins.length) throw new Error('Hace falta al menos un ADMIN');
  const adminIds = admins.map(idOf);

  const all = await list('restaurants');
  const venues = plan.venues.map((id) => {
    const venue = all.find((v) => idOf(v) === id);
    if (!venue) throw new Error(`No existe el local ${id}`);
    const current = venue.fields.companyId?.stringValue;
    if (current && current !== plan.id) throw new Error(`${id} ya es de otra empresa`);
    return venue;
  });

  const companyName = `${root}/companies/${plan.id}`;
  const exists = (await list('companies')).some((c) => c.name === companyName);
  const writes = exists ? [] : [{
    update: {
      name: companyName,
      fields: {
        id: text(plan.id),
        name: text(plan.name),
        admins: texts(adminIds),
        adminCards: map(Object.fromEntries(admins.map((u) => [idOf(u), map({
          name: u.fields.name ?? { nullValue: null },
          email: u.fields.email,
        })]))),
      },
    },
    currentDocument: { exists: false },
  }];

  const demoted = [];
  for (const venue of venues) {
    if (venue.fields.companyId?.stringValue === plan.id) continue;
    const members = (venue.fields.assignedUsers?.arrayValue?.values ?? [])
      .map((v) => v.stringValue).filter((uid) => !adminIds.includes(uid));
    const before = venue.fields.userRoles?.mapValue?.fields ?? {};
    const roles = Object.fromEntries(members.map((uid) => {
      const role = uid === venue.fields.ownerId?.stringValue
        ? OWNER : before[uid]?.stringValue ?? 'UserRole.viewer';
      if (role === OWNER) demoted.push(`${uid} en ${idOf(venue)}`);
      return [uid, text(role === OWNER ? MANAGER : role)];
    }));
    writes.push({
      update: {
        name: venue.name,
        fields: {
          companyId: text(plan.id), ownerId: text(''),
          assignedUsers: texts(members), userRoles: map(roles),
        },
      },
      // joinCode no lleva valor: se borra, porque ya no se entra con código.
      updateMask: { fieldPaths: ['companyId', 'ownerId', 'assignedUsers', 'userRoles', 'joinCode'] },
      // Si alguien lo cambió recién, falla en vez de perder ese cambio.
      currentDocument: { updateTime: venue.updateTime },
    });
  }
  // Todo junto: o queda la empresa con sus locales, o no cambia nada.
  if (apply && writes.length) await call(`${root}:commit`, { writes });
  return { created: !exists, venues: writes.length - (exists ? 0 : 1), demoted };
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? '').href) {
  const [project, file, flag] = process.argv.slice(2);
  if (!project) throw new Error('Uso: node tool/create_company.mjs <proyecto> [plan.json] [--apply]');
  if (!file) {
    console.table(await listVenues(project));
  } else {
    const apply = flag === '--apply';
    const done = await createCompany(project, JSON.parse(readFileSync(file, 'utf8')), { apply });
    console.log(`${apply ? 'Hecho' : 'Ensayo'}: ${done.created ? 'empresa nueva' : 'empresa existente'}, ${done.venues} locales.`);
    for (const who of done.demoted) console.log(`Pasa de dueño a gerente: ${who}`);
  }
}
