import { readFileSync } from 'node:fs';
import { initializeTestEnvironment } from '@firebase/rules-unit-testing';
import { doc, setDoc } from 'firebase/firestore';

const rule = (name) =>
  readFileSync(new URL(`../${name}`, import.meta.url), 'utf8');

export const createEnv = () =>
  initializeTestEnvironment({
    projectId: 'demo-mi-despensa',
    firestore: { rules: rule('firestore.rules') },
    storage: { rules: rule('storage.rules') },
  });

export const emailOf = (uid) => `${uid}@test.com`;

export const contextOf = (env, uid, { verified = true } = {}) =>
  env.authenticatedContext(uid, {
    email: emailOf(uid),
    email_verified: verified,
  });

export const profile = (uid, extra = {}) => ({
  uid,
  email: emailOf(uid),
  name: uid,
  role: 'UserRole.viewer',
  assignedRestaurants: [],
  ...extra,
});

export const venue = (id, ownerId, extra = {}) => ({
  id,
  name: `Local ${id}`,
  address: 'Calle 1',
  phoneNumber: null,
  managerNotes: 'nota interna',
  ownerId,
  assignedUsers: [ownerId],
  userRoles: { [ownerId]: 'UserRole.owner' },
  locationsInitialized: true,
  ...extra,
});

export const card = (uid) => ({ name: uid, email: emailOf(uid) });

export const company = (id, uid, extra = {}) => ({
  id, name: `Empresa ${id}`, admins: [uid], adminCards: { [uid]: card(uid) }, ...extra,
});

/** Local de una empresa: sin dueño propio, lo manejan sus ADMIN. */
export const companyVenue = (id, companyId, extra = {}) => ({
  ...venue(id, ''), companyId, assignedUsers: [], userRoles: {}, ...extra,
});

/** Local r1 con un usuario por rol, local r2 ajeno y un usuario sin local. */
export async function seed(env) {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    const put = (path, data) => setDoc(doc(db, path), data);
    for (const uid of ['owner', 'manager', 'employee', 'viewer']) {
      await put(`users/${uid}`, profile(uid, { assignedRestaurants: ['r1'] }));
    }
    await put('users/outsider', profile('outsider'));
    await put('users/other', profile('other', { assignedRestaurants: ['r2'] }));
    await put('users/admin', profile('admin', { role: 'UserRole.admin' }));

    await put(
      'restaurants/r1',
      venue('r1', 'owner', {
        assignedUsers: ['owner', 'manager', 'employee', 'viewer'],
        userRoles: {
          owner: 'UserRole.owner',
          manager: 'UserRole.restaurantManager',
          employee: 'UserRole.employee',
          viewer: 'UserRole.viewer',
        },
      }),
    );
    await put('restaurants/r2', venue('r2', 'other'));

    // Empresa c1 con dos locales; c2 es de otra gente.
    await put('users/boss', profile('boss'));
    await put('companies/c1', company('c1', 'boss'));
    await put('companies/c2', company('c2', 'other'));
    for (const id of ['v1', 'v2']) {
      await put(`restaurants/${id}`, companyVenue(id, 'c1', {
        assignedUsers: ['manager', 'employee'],
        userRoles: {
          manager: id === 'v1' ? 'UserRole.restaurantManager' : 'UserRole.employee',
          employee: 'UserRole.employee',
        },
      }));
      await put(`restaurants/${id}/inventoryItems/i1`, { quantity: 5 });
    }
    await put('restaurants/r1/members/employee', {
      uid: 'employee',
      name: 'employee',
      email: emailOf('employee'),
    });
    await put('restaurants/r1/inventoryItems/i1', { quantity: 5 });
    await put('restaurants/r1/locations/l1', { name: 'Frio' });
    await put('restaurants/r1/products/p1', { name: 'Lomo', isArchived: false });
    await put('products/legacy1', { name: 'Viejo', isArchived: false });
  });
}
