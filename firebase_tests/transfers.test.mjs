import { after, before, beforeEach, test } from 'node:test';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import {
  collection, deleteDoc, doc, getDoc, getDocs, increment, query, setDoc, updateDoc, where, writeBatch,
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
const T = 'companies/c1/transfers/t1';
const transfer = (uid, extra = {}) => ({
  fromVenueId: 'v1', fromVenueName: 'V1', toVenueId: 'v2', toVenueName: 'V2',
  venueIds: ['v1', 'v2'], itemId: 'i1', productId: 'p1', productName: 'Plato',
  unit: 'u', quantity: 4, item: { productUnit: 'u' }, categoryName: null,
  note: null, status: 'sent', sentBy: uid, sentByName: uid, sentAt: new Date(),
  ...extra,
});

const send = (uid, extra = {}, { cost = true, path = T } = {}) => {
  const db = as(uid);
  const data = transfer(uid, extra);
  const batch = writeBatch(db)
    .set(doc(db, path), data)
    .update(doc(db, `restaurants/${data.fromVenueId}/inventoryItems/i1`), { quantity: increment(-4) })
    .set(doc(db, 'activityLog/l1'), {
      userId: uid, restaurantId: data.fromVenueId, eventType: 'TRANSFER_SENT', details: { diff: -4 },
    });
  if (cost) batch.set(doc(db, `restaurants/${data.toVenueId}/itemCosts/t1`), { averageCostPrice: 2 });
  return batch.commit();
};

const close = (uid, status, extra = {}) => ({
  status, closedBy: uid, closedByName: uid, closedAt: new Date(), ...extra,
});

const receive = (uid, { received = 3, stock = received, item = 't1', productId = 'p1' } = {}) => {
  const db = as(uid);
  return writeBatch(db)
    .update(doc(db, T), close(uid, 'received', { receivedQuantity: received }))
    .set(doc(db, `restaurants/v2/inventoryItems/${item}`), { productId, quantity: stock })
    .set(doc(db, 'activityLog/l2'), {
      userId: uid, restaurantId: 'v2', eventType: 'TRANSFER_RECEIVED', details: { diff: received },
    })
    .commit();
};

test('gerente y ADMIN envían con su costo; un empleado no', async () => {
  await assertFails(send('employee'));
  await assertSucceeds(send('manager'));
  await seed(env);
  await assertSucceeds(send('boss'));
});

test('solo se envía desde un local que se administra', async () => {
  await assertFails(send('manager', {
    fromVenueId: 'v2', toVenueId: 'v1', venueIds: ['v2', 'v1'],
  }, { cost: false }));
});

test('no se envía a otra empresa, al mismo local ni con datos inventados', async () => {
  for (const extra of [
    { toVenueId: 'r2', venueIds: ['v1', 'r2'] },
    { toVenueId: 'v1', venueIds: ['v1', 'v1'] },
    { venueIds: ['v1', 'v2', 'r1'] },
    { quantity: 0 },
    { quantity: -4 },
    { sentBy: 'boss' },
    { status: 'received' },
    { item: { averageCostPrice: 2 } },
  ]) await assertFails(send('manager', extra, { cost: false }));
});

test('el envío no puede usar el id de un artículo del destino', async () => {
  await assertFails(send('manager', {}, { cost: false, path: 'companies/c1/transfers/i1' }));
});

test('un empleado del destino recibe lo que contó y no ve el costo', async () => {
  await assertSucceeds(send('manager'));
  await assertSucceeds(receive('employee'));
  await assertFails(getDoc(doc(as('employee'), 'restaurants/v2/itemCosts/t1')));
  await assertSucceeds(getDoc(doc(as('boss'), 'restaurants/v2/itemCosts/t1')));
});

test('puede sumarlo a un artículo que ya tiene', async () => {
  await assertSucceeds(send('manager'));
  const db = as('employee');
  await assertSucceeds(writeBatch(db)
    .update(doc(db, T), close('employee', 'received', { receivedQuantity: 4 }))
    .update(doc(db, 'restaurants/v2/inventoryItems/i1'), { quantity: increment(4) })
    .commit());
});

test('no entra más de lo contado, ni otro producto, ni dos veces', async () => {
  await assertSucceeds(send('manager'));
  await assertFails(receive('employee', { received: 5 }));
  await assertFails(receive('employee', { received: -1 }));
  await assertFails(receive('employee', { stock: 100 }));
  await assertFails(receive('employee', { item: 'otro' }));
  await assertFails(receive('employee', { productId: 'p9' }));
  await assertSucceeds(receive('employee'));
  await assertFails(receive('employee'));
});

const giveBack = (uid, { received = 4, returned = 2, stock = received - returned, back = {}, extra = {}, skip } = {}) => {
  const db = as(uid);
  const batch = writeBatch(db);
  if (skip !== 'cierre') {
    batch.update(doc(db, T), close(uid, 'received', {
      receivedQuantity: received, returnedQuantity: returned, returnId: 't2', ...extra,
    }));
  }
  if (skip !== 'vuelta') {
    batch.set(doc(db, 'companies/c1/transfers/t2'), transfer(uid, {
      fromVenueId: 'v2', fromVenueName: 'V2', toVenueId: 'v1', toVenueName: 'V1',
      venueIds: ['v2', 'v1'], itemId: 't1', quantity: returned, returnOf: 't1', ...back,
    }));
  }
  if (stock > 0) batch.set(doc(db, 'restaurants/v2/inventoryItems/t1'), { productId: 'p1', quantity: stock });
  return batch.commit();
};

test('un empleado devuelve lo que no hace falta y el origen lo recibe', async () => {
  await assertSucceeds(send('manager'));
  await assertSucceeds(giveBack('employee'));
  await assertFails(giveBack('employee'));
  const db = as('employee');
  const back = 'companies/c1/transfers/t2';
  await assertFails(updateDoc(doc(db, back), close('employee', 'received', {
    receivedQuantity: 2, returnedQuantity: 1, returnId: 't3',
  })));
  await assertSucceeds(writeBatch(db)
    .update(doc(db, back), close('employee', 'received', { receivedQuantity: 2 }))
    .update(doc(db, 'restaurants/v1/inventoryItems/i1'), { quantity: increment(2) })
    .commit());
});

test('se puede devolver todo', async () => {
  await assertSucceeds(send('manager'));
  await assertSucceeds(giveBack('employee', { returned: 4 }));
});

test('no se devuelve de más, ni otra cosa, ni a otro lado', async () => {
  await assertSucceeds(send('manager'));
  for (const options of [
    { returned: 5, stock: 0 },
    { returned: 0 },
    { stock: 4 },
    { back: { quantity: 3 } },
    { back: { productId: 'p9' } },
    { back: { fromVenueId: 'v1', toVenueId: 'v2', venueIds: ['v1', 'v2'] } },
    { back: { returnOf: 'otro' } },
    { extra: { returnId: 'otro' } },
    { skip: 'vuelta' },
    { skip: 'cierre', stock: 0 },
  ]) await assertFails(giveBack('employee', options));
  await assertFails(giveBack('other'));
  await assertSucceeds(giveBack('employee'));
});

test('cancela quien administra el origen, y solo si no se recibió', async () => {
  const cancel = (uid) => {
    const db = as(uid);
    return writeBatch(db)
      .update(doc(db, T), close(uid, 'cancelled'))
      .update(doc(db, 'restaurants/v1/inventoryItems/i1'), { quantity: increment(4) })
      .delete(doc(db, 'restaurants/v2/itemCosts/t1'))
      .commit();
  };
  await assertSucceeds(send('manager'));
  await assertFails(cancel('employee'));
  await assertSucceeds(cancel('manager'));
  await assertFails(receive('employee'));
  await seed(env);
  await assertSucceeds(setDoc(doc(as('employee'), 'companies/c1/staff/employee'), { venueId: 'v2' }));
  await assertSucceeds(send('manager'));
  await assertSucceeds(receive('employee'));
  await assertFails(cancel('manager'));
});

test('un gerente de otro local no toca los costos sin un envío', async () => {
  const costs = doc(as('manager'), 'restaurants/v2/itemCosts/i1');
  await assertFails(setDoc(costs, { averageCostPrice: 9 }));
  await assertFails(deleteDoc(costs));
  await assertSucceeds(send('manager'));
  const sent = doc(as('manager'), 'restaurants/v2/itemCosts/t1');
  await assertFails(setDoc(sent, { averageCostPrice: 9 }));
  await assertFails(deleteDoc(sent));
});

test('los envíos los ve la empresa y nadie más; no se borran', async () => {
  await assertSucceeds(send('manager'));
  const list = (uid) => getDocs(query(
    collection(as(uid), 'companies/c1/transfers'), where('venueIds', 'array-contains', 'v2')));
  for (const uid of ['boss', 'manager', 'employee']) await assertSucceeds(list(uid));
  for (const uid of ['other', 'outsider', 'owner']) await assertFails(list(uid));
  await assertFails(deleteDoc(doc(as('boss'), T)));
});

test('la lista de locales la escribe un ADMIN y la lee el personal', async () => {
  const names = 'companies/c1/venues';
  await assertSucceeds(setDoc(doc(as('boss'), `${names}/v1`), { name: 'V1', currency: null }));
  await assertFails(setDoc(doc(as('manager'), `${names}/v1`), { name: 'X', currency: null }));
  // El nombre de la empresa va ahí; los correos de los ADMIN, no.
  await assertSucceeds(setDoc(doc(as('boss'), `${names}/v1`),
    { name: 'V1', currency: null, companyName: 'Grupo' }));
  await assertFails(setDoc(doc(as('boss'), `${names}/v1`),
    { name: 'V1', currency: null, admins: ['boss'] }));
  for (const uid of ['boss', 'manager', 'employee']) {
    await assertSucceeds(getDocs(collection(as(uid), names)));
  }
  for (const uid of ['other', 'outsider']) await assertFails(getDocs(collection(as(uid), names)));
});
