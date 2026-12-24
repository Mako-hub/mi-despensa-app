import { after, before, beforeEach, test } from 'node:test';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import {
  collection, deleteDoc, doc, getDocs, increment, query, setDoc, updateDoc, where, writeBatch,
} from 'firebase/firestore';
import { contextOf, createEnv, seed } from './helpers.mjs';

// "manager" es gerente en v1 y empleado en v2; "employee", empleado en los dos.
let env;
before(async () => { env = await createEnv(); });
after(() => env.cleanup());
beforeEach(async () => {
  await seed(env);
  for (const [uid, venueId] of [['manager', 'v1'], ['employee', 'v2']]) {
    await assertSucceeds(setDoc(doc(as(uid), `companies/c1/staff/${uid}`), { venueId }));
  }
});

const as = (uid) => contextOf(env, uid).firestore();
const R = 'companies/c1/requests/q1';
const names = { fromVenueName: 'A', toVenueName: 'B', productName: 'Plato', unit: 'u', note: null };

// Por defecto v1 le pide a v2.
const ask = (uid, extra = {}, path = R) => setDoc(doc(as(uid), path), {
  ...names, fromVenueId: 'v2', toVenueId: 'v1', venueIds: ['v2', 'v1'], productId: 'p1',
  quantity: 4, status: 'open', requestedBy: uid, requestedByName: uid, requestedAt: new Date(),
  ...extra,
});
const toV1 = { fromVenueId: 'v1', toVenueId: 'v2', venueIds: ['v1', 'v2'] };

const close = (uid, status, extra = {}) => ({
  status, closedBy: uid, closedByName: uid, closedAt: new Date(), ...extra,
});
const answer = (uid, status, extra) => updateDoc(doc(as(uid), R), close(uid, status, extra));

const accept = (uid, sent = {}) => {
  const db = as(uid);
  return writeBatch(db)
    .set(doc(db, 'companies/c1/transfers/t1'), {
      ...names, ...toV1, itemId: 'i1', productId: 'p1', quantity: 4, item: {}, categoryName: null,
      status: 'sent', sentBy: uid, sentByName: uid, sentAt: new Date(), ...sent,
    })
    .update(doc(db, 'restaurants/v1/inventoryItems/i1'), { quantity: increment(-4) })
    .update(doc(db, R), close(uid, 'accepted', { transferId: 't1' }))
    .commit();
};

test('pide quien administra el local que lo necesita', async () => {
  await assertSucceeds(ask('manager'));
  await assertSucceeds(ask('boss', {}, 'companies/c1/requests/q2'));
  await assertFails(ask('employee', {}, 'companies/c1/requests/q3'));
  await assertFails(ask('manager', toV1, 'companies/c1/requests/q3'));
  await assertFails(ask('other', {}, 'companies/c1/requests/q3'));
});

test('no se pide a otra empresa, al mismo local ni con datos inventados', async () => {
  for (const extra of [
    { fromVenueId: 'r2', venueIds: ['r2', 'v1'] },
    { fromVenueId: 'v1', venueIds: ['v1', 'v1'] },
    { venueIds: ['v2', 'v1', 'r1'] },
    { quantity: 0 },
    { requestedBy: 'boss' },
    { status: 'accepted' },
    { extra: 1 },
  ]) await assertFails(ask('manager', extra));
});

test('acepta quien administra el origen, junto con el envío', async () => {
  await assertSucceeds(ask('boss', toV1));
  await assertFails(accept('employee'));
  await assertFails(answer('manager', 'accepted'));
  await assertFails(answer('manager', 'accepted', { transferId: 'nada' }));
  await assertFails(accept('manager', { productId: 'p9' }));
  await assertSucceeds(accept('manager'));
  await assertFails(answer('manager', 'declined'));
});

test('rechaza el origen y cancela el que pidió', async () => {
  await assertSucceeds(ask('boss', toV1));
  await assertFails(answer('employee', 'declined'));
  await assertFails(answer('manager', 'cancelled'));
  await assertFails(answer('manager', 'declined', { quantity: 1 }));
  await assertSucceeds(answer('manager', 'declined'));
  await seed(env);
  await assertSucceeds(setDoc(doc(as('manager'), 'companies/c1/staff/manager'), { venueId: 'v1' }));
  await assertSucceeds(ask('manager'));
  await assertFails(answer('manager', 'declined'));
  await assertSucceeds(answer('manager', 'cancelled'));
});

test('los pedidos los ve la empresa y nadie más; no se borran', async () => {
  await assertSucceeds(ask('manager'));
  const list = (uid) => getDocs(query(
    collection(as(uid), 'companies/c1/requests'), where('venueIds', 'array-contains', 'v1')));
  for (const uid of ['boss', 'manager', 'employee']) await assertSucceeds(list(uid));
  for (const uid of ['other', 'outsider', 'owner']) await assertFails(list(uid));
  await assertFails(deleteDoc(doc(as('boss'), R)));
});

test('un gerente ve el stock de los otros locales de su empresa, sin precios', async () => {
  await env.withSecurityRulesDisabled((ctx) => updateDoc(doc(ctx.firestore(), 'restaurants/v2'), {
    assignedUsers: ['employee'], userRoles: { employee: 'UserRole.employee' },
  }));
  const items = (uid, id, name = 'inventoryItems') =>
    getDocs(collection(as(uid), `restaurants/${id}/${name}`));
  await assertSucceeds(items('manager', 'v2'));
  await assertFails(items('manager', 'v2', 'itemCosts'));
  await assertFails(items('manager', 'r2'));
  await assertFails(updateDoc(doc(as('manager'), 'restaurants/v2/inventoryItems/i1'), { quantity: 1 }));
  for (const uid of ['other', 'owner', 'outsider']) await assertFails(items(uid, 'v2'));
});

test('un empleado no ve el stock de un local donde no trabaja', async () => {
  await env.withSecurityRulesDisabled((ctx) => updateDoc(doc(ctx.firestore(), 'restaurants/v1'), {
    assignedUsers: ['manager'], userRoles: { manager: 'UserRole.restaurantManager' },
  }));
  await assertFails(getDocs(collection(as('employee'), 'restaurants/v1/inventoryItems')));
  await assertSucceeds(getDocs(collection(as('employee'), 'restaurants/v2/inventoryItems')));
});
